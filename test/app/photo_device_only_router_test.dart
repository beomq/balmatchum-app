import 'dart:io';

import 'package:balmatchum_app/app/dependencies.dart';
import 'package:balmatchum_app/app/router.dart';
import 'package:balmatchum_app/features/billing/billing_providers.dart';
import 'package:balmatchum_app/features/first_meeting/domain/first_meeting.dart';
import 'package:balmatchum_app/features/first_meeting/first_meeting_providers.dart';
import 'package:balmatchum_app/features/first_meeting/meeting_theme.dart';
import 'package:balmatchum_app/features/photo/photo_screen.dart';
import 'package:balmatchum_client/balmatchum_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import '../features/first_meeting/domain/authenticated_profile_test.dart'
    show Profiles, view;
import '../features/first_meeting/domain/first_meeting_test.dart'
    show MemoryStorage;
import '../features/photo/photo_editor_test.dart' show photoFixture;
import '../features/photo/photo_screen_test.dart' show idle;
import '../features/photo/photo_start_test.dart' show tapAndWait;

class _Server extends Client {
  _Server() : super('https://server.test/');
  final calls = <String>[];

  @override
  Future<T> callServerEndpoint<T>(
    String endpoint,
    String method,
    Map<String, dynamic> args, {
    bool authenticated = true,
  }) async {
    calls.add('$endpoint.$method');
    if (endpoint == 'photo' && method == 'listMine') {
      return <PhotoView>[] as T;
    }
    throw StateError('Unexpected server call: $endpoint.$method');
  }
}

class _Picker extends ImagePickerPlatform {
  _Picker(this.bytes);
  final Uint8List bytes;
  final sources = <ImageSource>[];

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    return XFile.fromData(bytes, mimeType: 'image/png');
  }
}

class _Http extends Fake implements HttpClient {
  final calls = <String>[];

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    calls.add('$method $url');
    throw const SocketException('Unexpected photo HTTP');
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  void close({bool force = false}) {}
}

class _Network extends HttpOverrides {
  final http = _Http();
  @override
  HttpClient createHttpClient(SecurityContext? context) => http;
}

void main() {
  testWidgets('signed-in photo select, edit, save and share stay on device', (
    tester,
  ) async {
    final server = _Server();
    addTearDown(server.close);
    final network = _Network();
    final previousHttp = HttpOverrides.current;
    HttpOverrides.global = network;
    addTearDown(() => HttpOverrides.global = previousHttp);
    final previousPicker = ImagePickerPlatform.instance;
    final picker = _Picker((await tester.runAsync(photoFixture))!);
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    // Use the platform adapter used by the real route; only OS operations
    // and network boundaries are replaced.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    Uint8List? saved;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final temporary = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('photo-share-'),
    ))!;
    addTearDown(() => temporary.delete(recursive: true));
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(paths, (_) async => temporary.path);
    addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
    const gallery = MethodChannel('gal');
    messenger.setMockMethodCallHandler(gallery, (call) async {
      if (call.method == 'requestAccess') return true;
      if (call.method == 'putImageBytes') {
        saved = (call.arguments as Map)['bytes'] as Uint8List;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(gallery, null));
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    Uint8List? shared;
    messenger.setMockMethodCallHandler(share, (call) async {
      final paths = (call.arguments as Map)['paths'] as List;
      shared = await File(paths.single as String).readAsBytes();
      return '';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(share, null));
    final profiles = Profiles()..current = view(name: '기기친구');
    final meeting = FirstMeetingController(
      storage: MemoryStorage(),
      profileRepository: profiles,
    );
    await meeting.initialize();
    addTearDown(meeting.dispose);
    final container = ProviderContainer(
      overrides: [
        authenticatedMeetingControllerProvider.overrideWithValue(meeting),
        authenticatedAccountProvider.overrideWithValue('signed-in-account'),
        clientProvider.overrideWithValue(server),
        billingControllerProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider)..go('/photo');
    await tester.runAsync(
      () => tester.pumpWidget(
        MaterialApp.router(theme: meetingTheme(), routerConfig: router),
      ),
    );
    final state = tester.state<PhotoScreenState>(find.byType(PhotoScreen));
    await tester.runAsync(() => idle(state));
    await tester.pumpAndSettle();
    await tapAndWait(tester, state, 'photo_gallery');
    expect(picker.sources, [ImageSource.gallery]);
    expect(find.byKey(const ValueKey('photo_canvas')), findsOneWidget);
    await tapAndWait(tester, state, 'photo_flip');
    await tapAndWait(tester, state, 'photo_save');
    expect(saved, isNotNull);
    expect(saved, orderedEquals(state.editor.savedPng!));
    expect(find.byKey(const ValueKey('photo_saved_notice')), findsOneWidget);
    await tapAndWait(tester, state, 'photo_share');
    expect(shared, orderedEquals(saved!));
    expect(
      server.calls,
      isEmpty,
      reason: 'Photo bytes and metadata must never reach the server',
    );
    expect(network.http.calls, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });
}
