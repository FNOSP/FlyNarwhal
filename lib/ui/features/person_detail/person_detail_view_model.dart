import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/constants/app_constants.dart';
import '../../../data/models/media_request_models.dart';
import '../../../data/models/person_models.dart';
import '../../../domain/entities/action_result.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/providers.dart';
import '../../settings/app_language.dart';

part 'person_detail_view_model.g.dart';

/// Aggregated state for the person detail page.
class PersonDetailState {
  final PersonResponse person;
  final List<PersonItemList> actorWorks;
  final List<PersonItemList> directorWorks;
  final List<PersonItemList> screenplayWorks;
  final List<PersonItemList> producerWorks;

  const PersonDetailState({
    required this.person,
    this.actorWorks = const [],
    this.directorWorks = const [],
    this.screenplayWorks = const [],
    this.producerWorks = const [],
  });

  PersonDetailState copyWith({
    PersonResponse? person,
    List<PersonItemList>? actorWorks,
    List<PersonItemList>? directorWorks,
    List<PersonItemList>? screenplayWorks,
    List<PersonItemList>? producerWorks,
  }) {
    return PersonDetailState(
      person: person ?? this.person,
      actorWorks: actorWorks ?? this.actorWorks,
      directorWorks: directorWorks ?? this.directorWorks,
      screenplayWorks: screenplayWorks ?? this.screenplayWorks,
      producerWorks: producerWorks ?? this.producerWorks,
    );
  }
}

/// The server has no record for this person guid (business code -6). The web
/// client renders its generic empty state instead of an error, so the page
/// does the same.
class PersonNotFoundException implements Exception {
  const PersonNotFoundException();
}

@riverpod
class PersonDetailNotifier extends _$PersonDetailNotifier {
  Future<PersonDetailState> _load(String guid) async {
    final remote = ref.read(mediaRemoteDataSourceProvider);

    Future<List<PersonItemList>> worksByJob(String job) async {
      final result = await remote.getPersonItemList(
        PersonItemListRequest(personGuid: guid, job: job),
      );
      return result.dataOrNull ?? const <PersonItemList>[];
    }

    final personResult = await remote.getPerson(guid);
    if (personResult.isFailure) {
      final failure = personResult.failureOrNull;
      if (failure?.code == ResponseCodes.notFoundBusiness) {
        throw const PersonNotFoundException();
      }
      throw failure ?? const PersonNotFoundException();
    }
    final person = personResult.getOrThrow();

    final works = await Future.wait([
      worksByJob('Actor'),
      worksByJob('Director'),
      worksByJob('Screenplay'),
      worksByJob('Producer'),
    ]);

    return PersonDetailState(
      person: person,
      actorWorks: works[0],
      directorWorks: works[1],
      screenplayWorks: works[2],
      producerWorks: works[3],
    );
  }

  @override
  FutureOr<PersonDetailState> build(String guid) async {
    return _load(guid);
  }

  Future<void> refresh() async {
    // Show an explicit loading state while refreshing person details.
    ref.read(mediaRemoteDataSourceProvider).invalidateDetailCache(guid);
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _load(guid));
  }

  /// Toggles the person's favorite state and updates the local page state.
  Future<ActionResult> toggleFavorite() async {
    final l10n = lookupAppLocalizations(
      AppLanguage.localeFromValue(ref.read(settingsProvider).language),
    );
    final person = state.value?.person;
    if (person == null) {
      return ActionResult(
        guid: guid,
        success: false,
        message: l10n.personNoData,
        previousState: false,
      );
    }
    final isFavorite = person.isFavorite == 1;
    try {
      final response = await ref
          .read(mediaRemoteDataSourceProvider)
          .toggleFavorite(
            ItemGuidRequest(itemGuid: guid),
            isFavorite: isFavorite,
          );
      if (response.getOrElse(false)) {
        final current = state.value!;
        state = AsyncValue.data(
          current.copyWith(
            person: current.person.copyWith(isFavorite: isFavorite ? 0 : 1),
          ),
        );
        return ActionResult(
          guid: guid,
          success: true,
          message: isFavorite
              ? l10n.personFavoriteToastRemoved
              : l10n.personFavoriteToastAdded,
          previousState: isFavorite,
        );
      }
      return ActionResult(
        guid: guid,
        success: false,
        message:
            response.failureOrNull?.displayMessage ?? l10n.toastOperationFailed,
        previousState: isFavorite,
      );
    } catch (e) {
      return ActionResult(
        guid: guid,
        success: false,
        message: '$e',
        previousState: isFavorite,
      );
    }
  }
}
