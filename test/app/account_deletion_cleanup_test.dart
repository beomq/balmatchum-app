import 'dart:io';

import 'package:balmatchum_app/app/dependencies.dart';
import 'package:balmatchum_app/features/auth/kakao_auth_service.dart';
import 'package:balmatchum_client/balmatchum_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'resumed account deletion removes only that account photo cache',
    () async {
      final root = await Directory.systemTemp.createTemp('deletion-cleanup-');
      addTearDown(() => root.delete(recursive: true));
      final support = await Directory('${root.path}/support').create();
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger = binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) async => support.path);
      addTearDown(() => messenger.setMockMethodCallHandler(paths, null));

      final accountA = await Directory('${support.path}/photo-cache/A/nested')
          .create(recursive: true);
      await File('${accountA.path}/photo.jpg').writeAsBytes([1, 2, 3]);
      final accountB = await Directory('${support.path}/photo-cache/B')
          .create(recursive: true);
      final otherPhoto = await File('${accountB.path}/photo.jpg')
          .writeAsBytes([4, 5, 6]);
      final album = await Directory('${root.path}/album').create();
      final albumPhoto = await File('${album.path}/photo.jpg')
          .writeAsBytes([7, 8, 9]);
      // Resume a confirmed server deletion through the app's real assembly.
      await File('${support.path}/deletion-A').writeAsString('deleted');
      final client = Client('http://localhost:1/');
      addTearDown(client.close);
      final container = ProviderContainer(
        overrides: [
          authenticatedAccountProvider.overrideWithValue('A'),
          clientProvider.overrideWithValue(client),
          accountClientPoolProvider.overrideWithValue(null),
          homeBootstrapProvider.overrideWithValue(null),
          logoutProvider.overrideWithValue(
            () async => const LogoutOutcome(
              session: SessionLogoutOutcome(
                serverRevoked: true,
                localCleared: true,
              ),
              sdkLoggedOut: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(accountDeletionProvider)!.delete();

      expect(
        await Directory('${support.path}/photo-cache/A').exists(),
        isFalse,
      );
      expect(await accountB.exists(), isTrue);
      expect(await otherPhoto.readAsBytes(), [4, 5, 6]);
      expect(await albumPhoto.readAsBytes(), [7, 8, 9]);
    },
  );
}
