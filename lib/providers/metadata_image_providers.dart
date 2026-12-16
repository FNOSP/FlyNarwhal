import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/datasources/remote/metadata_image_remote_data_source.dart';
import 'providers.dart';

/// Authenticated metadata image operations.
final metadataImageRemoteDataSourceProvider =
    Provider<MetadataImageRemoteDataSource>(
      (ref) => MetadataImageRemoteDataSource(ref.watch(dioClientProvider)),
    );
