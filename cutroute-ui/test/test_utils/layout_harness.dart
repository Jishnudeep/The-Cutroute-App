import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/theme/orange_theme.dart';

/// Pumps [widget] at the given logical viewport dimensions and [textScale],
/// wrapped in [OrangeTheme.data] and a [ProviderScope] (or [container]).
Future<void> pumpAtScale(
  WidgetTester tester,
  Widget widget, {
  double width = 360,
  double height = 640,
  double textScale = 1.0,
  bool boldText = false,
  List<Override> overrides = const [],
  ProviderContainer? container,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final app = MaterialApp(
    theme: OrangeTheme.data,
    builder: (context, child) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          boldText: boldText,
        ),
        child: child ?? const SizedBox.shrink(),
      );
    },
    home: widget,
  );

  if (container != null) {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: app),
    );
  } else {
    await tester.pumpWidget(ProviderScope(overrides: overrides, child: app));
  }
}

/// Fails if any Flutter exception (including RenderFlex overflow) was thrown.
void expectNoOverflow(WidgetTester tester) {
  Object? exception = tester.takeException();
  while (exception != null) {
    if (exception is FlutterError &&
        exception.message.toLowerCase().contains('overflowed')) {
      fail(
        "Layout overflow detected: ${exception.diagnostics.map((d) => d.toStringDeep()).join("\n")}",
      );
    }
    fail('Unexpected Flutter exception: $exception');
  }
}

/// Asserts every widget matched by [finder] has rendered size >= [minSize]
/// in both width and height.
void expectMinTapTarget(
  WidgetTester tester,
  Finder finder, [
  double minSize = 48.0,
]) {
  expect(finder, findsAtLeastNWidgets(1));
  for (final element in finder.evaluate()) {
    final renderObject = element.renderObject;
    expect(
      renderObject,
      isA<RenderBox>(),
      reason: 'Target $element does not have a RenderBox',
    );
    final size = (renderObject! as RenderBox).size;
    expect(
      size.width,
      greaterThanOrEqualTo(minSize),
      reason: 'Tap target width ${size.width} < $minSize for ${element.widget}',
    );
    expect(
      size.height,
      greaterThanOrEqualTo(minSize),
      reason:
          'Tap target height ${size.height} < $minSize for ${element.widget}',
    );
  }
}
