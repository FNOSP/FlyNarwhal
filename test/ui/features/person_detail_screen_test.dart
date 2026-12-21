import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/media_remote_data_source.dart';
import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:fly_narwhal/data/models/media_request_models.dart';
import 'package:fly_narwhal/data/models/person_models.dart';
import 'package:fly_narwhal/data/models/user_info.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/global_refresh.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/person_detail/person_detail_screen.dart';

class _Admin extends UserInfoNotifier {
  _Admin(Ref ref)
    : super(
        ref.read(preferencesManagerProvider),
        ref.read(userRemoteDataSourceProvider),
        () async {},
      ) {
    state = AsyncValue.data(
      UserInfo(guid: 'admin', username: 'admin', isAdmin: 1),
    );
  }
}

class _FakePersonSource implements MediaRemoteDataSource {
  _FakePersonSource({int isFavorite = 0})
    : person = PersonResponse(
        guid: 'person-1',
        name: 'Paul Mason',
        originalName: 'Paul Mason',
        isFavorite: isFavorite,
        trimId: 'tp5330769',
        isOfficial: true,
      );

  PersonResponse person;
  final favoriteCalls = <({String guid, bool isFavorite})>[];
  final refreshes = <bool>[];
  Map<String, dynamic>? saved;
  Map<String, dynamic> editDetail = {
    'guid': 'person-1',
    'trim_id': 'tp5330769',
    'is_official': true,
    'name': 'Paul Mason',
    'name_locked': false,
    'biography': 'Bio',
    'biography_locked': false,
    'profile_path': '',
    'profile_path_locked': false,
  };

  int refreshEvents = 0;

  @override
  Future<ApiResult<PersonResponse>> getPerson(String guid) async =>
      Success(person);

  @override
  Future<ApiResult<List<PersonItemList>>> getPersonItemList(
    PersonItemListRequest request,
  ) async {
    if (request.job == 'Producer') {
      return Success([
        PersonItemList(guid: 'producer-work', title: 'Producer Work'),
      ]);
    }
    return const Success([]);
  }

  @override
  Future<ApiResult<bool>> toggleFavorite(
    ItemGuidRequest request, {
    required bool isFavorite,
  }) async {
    favoriteCalls.add((guid: request.itemGuid, isFavorite: isFavorite));
    person = person.copyWith(isFavorite: isFavorite ? 0 : 1);
    return const Success(true);
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> getPersonEditDetail(
    String guid,
  ) async => Success({...editDetail});

  @override
  Future<ApiResult<bool>> savePersonEditDetail(
    String guid,
    Map<String, dynamic> fields,
  ) async {
    saved = {...fields};
    return const Success(true);
  }

  @override
  Future<ApiResult<bool>> refreshPersonMetadata(
    String guid, {
    bool missingOnly = false,
  }) async {
    refreshes.add(missingOnly);
    return const Success(true);
  }

  @override
  void invalidateDetailCache(String guid) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRefreshManager extends GlobalRefreshManager {
  _FakeRefreshManager(super.ref, this.source);
  final _FakePersonSource source;

  @override
  Future<GlobalRefreshRequest> requestRefresh({
    ItemMetadataUpdate? metadata,
  }) async {
    source.refreshEvents++;
    return GlobalRefreshRequest(
      id: source.refreshEvents,
      onBaseMediaLibraryRefresh: () async {},
    );
  }
}

late SharedPreferences _prefs;

Widget _app(_FakePersonSource source) => ProviderScope(
  overrides: [
    mediaRemoteDataSourceProvider.overrideWithValue(source),
    sharedPreferencesProvider.overrideWithValue(_prefs),
    userInfoProvider.overrideWith(_Admin.new),
    globalRefreshManagerProvider.overrideWith(
      (ref) => _FakeRefreshManager(ref, source),
    ),
  ],
  child: FluentApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: const PersonDetailScreen(guid: 'person-1'),
  ),
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  testWidgets('person page renders the producer works section', (
    tester,
  ) async {
    final source = _FakePersonSource();
    await tester.pumpWidget(_app(source));
    await tester.pumpAndSettle();
    expect(find.text('As producer'), findsOneWidget);
    expect(find.text('Producer Work'), findsOneWidget);
  });

  testWidgets('person header toggles favorite and restores state', (
    tester,
  ) async {
    final source = _FakePersonSource();
    await tester.pumpWidget(_app(source));
    await tester.pumpAndSettle();

    final favorite = find.byKey(const ValueKey('person-favorite-person-1'));
    expect(favorite, findsOneWidget);
    expect(find.byKey(const ValueKey('person-more-person-1')), findsOneWidget);

    await tester.tap(favorite);
    await tester.pumpAndSettle();
    expect(source.favoriteCalls, [(guid: 'person-1', isFavorite: false)]);

    await tester.tap(favorite);
    await tester.pumpAndSettle();
    expect(source.favoriteCalls.last, (guid: 'person-1', isFavorite: true));
    expect(source.person.isFavorite, 0);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('person more menu opens edit and refresh dialogs', (
    tester,
  ) async {
    final source = _FakePersonSource();
    await tester.pumpWidget(_app(source));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('person-more-person-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('metadata-refresh-person-1')), findsOne);
    expect(find.byKey(const ValueKey('metadata-edit-person-1')), findsOne);

    await tester.tap(find.byKey(const ValueKey('metadata-edit-person-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('metadata-name')), findsOne);
    expect(
      find.byKey(const ValueKey('metadata-image-profile_path')),
      findsOne,
    );
    expect(find.byKey(const ValueKey('metadata-biography')), findsOne);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('person-more-person-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('metadata-refresh-person-1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('person-metadata-missing-true')),
      findsOne,
    );
    await tester.tap(
      find.byKey(const ValueKey('person-metadata-missing-true')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(source.refreshes, [true]);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(source.refreshEvents, 0);
  });

  testWidgets('person edit dialog saves full payload', (tester) async {
    final source = _FakePersonSource();
    await tester.pumpWidget(_app(source));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('person-more-person-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('metadata-edit-person-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(source.saved, {
      'is_official': true,
      'name': 'Paul Mason',
      'name_locked': false,
      'biography': 'Bio',
      'biography_locked': false,
      'profile_path': '',
      'profile_path_locked': false,
    });
    expect(source.refreshEvents, 1);
  });
}
