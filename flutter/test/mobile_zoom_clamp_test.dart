import 'package:flutter/widgets.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

class _Input extends Fake implements InputModel {
  @override
  Future<void> moveMouse(double x, double y) async {}
}

class _FFI extends Fake implements FFI {
  _FFI() {
    ffiModel = FfiModel(WeakReference(this));
    cursorModel = CursorModel(WeakReference(this));
    imageModel = ImageModel(WeakReference(this));
    canvasModel = CanvasModel(WeakReference(this));
  }
  @override
  final SessionID sessionId = const Uuid().v4obj();
  @override
  final InputModel inputModel = _Input();
  @override
  late final FfiModel ffiModel;
  @override
  late final CursorModel cursorModel;
  @override
  late final ImageModel imageModel;
  @override
  late final CanvasModel canvasModel;
}

const _screen = Size(400, 800);
const _keyboard = 300.0;

/// A phone showing a [width] x [height] frame, pinched out as far as it goes.
Future<_FFI> _connect(WidgetTester tester, int width, int height,
    {int? scaledWidth}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = _screen;
  addTearDown(tester.view.reset);
  final ffi = _FFI();
  if (scaledWidth != null) {
    final pi = ffi.ffiModel.pi;
    pi.platform = kPeerPlatformLinux;
    pi.currentDisplay = 0;
    pi.displays.value = [
      ffi.ffiModel.evtToDisplay(
          {'width': width, 'height': height, 'scaled_width': scaledWidth})
    ];
  }
  await tester.runAsync(() async {
    await ffi.imageModel
        .update(await createTestImage(width: width, height: height));
  });
  addTearDown(ffi.imageModel.disposeImage);
  // The app measures the viewport in updateViewStyle() when the session starts.
  ffi.canvasModel.updateSize();
  ffi.canvasModel.updateScale(0.001, Offset.zero);
  return ffi;
}

Future<void> _openKeyboard(WidgetTester tester, _FFI ffi) async {
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  ffi.cursorModel.keyHelpToolsVisibilityChanged(
      Rect.fromLTWH(0, 0, _screen.width, 40), true);
  await tester.pump(const Duration(milliseconds: 150));
}

/// The keyboard is reported hidden before it has slid away, so its inset is
/// still there when the canvas reacts.
Future<void> _closeKeyboard(WidgetTester tester, _FFI ffi) async {
  ffi.cursorModel.keyHelpToolsVisibilityChanged(null, false);
  await tester.pump(const Duration(milliseconds: 150));
  tester.view.viewInsets = FakeViewPadding.zero;
}

void main() {
  setUp(() => isMobile = true);
  tearDown(() => isMobile = false);

  testWidgets('the image stays centred in the screen after the keyboard closes',
      (tester) async {
    final ffi = await _connect(tester, 1600, 900);
    final canvas = ffi.canvasModel;
    expect(canvas.scale, 0.25);
    expect(canvas.y, (800 - 225) / 2);

    await _openKeyboard(tester, ffi);
    await _closeKeyboard(tester, ffi);
    canvas.panY(-1);

    expect(canvas.y, (800 - 225) / 2);
  });

  testWidgets('a pinch made while typing survives closing the keyboard',
      (tester) async {
    final ffi = await _connect(tester, 1600, 900);
    final canvas = ffi.canvasModel;
    await _openKeyboard(tester, ffi);
    canvas.updateScale(2, const Offset(200, 200));

    await _closeKeyboard(tester, ffi);

    expect(canvas.scale, 0.5);
    expect(canvas.y, (800 - 450) / 2);
  });

  testWidgets('a scaled Linux display cannot be pinched out below fit',
      (tester) async {
    final ffi = await _connect(tester, 3200, 1800, scaledWidth: 1600);
    final canvas = ffi.canvasModel;

    // Drawn at half its pixel size, so 400 wide at scale 0.25.
    expect(canvas.scale, 0.25);
    expect(canvas.x, 0);
    expect(canvas.y, (800 - 225) / 2);
  });
}
