import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/core/widgets/kinetic_bottom_nav.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/screens/profile_screen.dart';
import '../test_utils/fake_profile_repository.dart';
import '../test_utils/layout_harness.dart';

Future<void> _loadSdkFonts() async {
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ??
      File(
        Platform.resolvedExecutable,
      ).parent.parent.parent.parent.parent.parent.path;
  final sep = Platform.pathSeparator;
  final regular = File(
    '$flutterRoot${sep}bin${sep}cache${sep}artifacts${sep}material_fonts${sep}roboto-regular.ttf',
  );
  final medium = File(
    '$flutterRoot${sep}bin${sep}cache${sep}artifacts${sep}material_fonts${sep}roboto-medium.ttf',
  );
  final bold = File(
    '$flutterRoot${sep}bin${sep}cache${sep}artifacts${sep}material_fonts${sep}roboto-bold.ttf',
  );
  for (final f in [regular, medium, bold]) {
    if (!f.existsSync()) fail('Missing SDK font ${f.path}');
  }
  final regBytes = ByteData.sublistView(regular.readAsBytesSync());
  final medBytes = ByteData.sublistView(medium.readAsBytesSync());
  final boldBytes = ByteData.sublistView(bold.readAsBytesSync());

  final families = <String, ByteData>{
    GoogleFonts.inter().fontFamily!: regBytes,
    GoogleFonts.inter(fontWeight: FontWeight.w500).fontFamily!: medBytes,
    GoogleFonts.inter(fontWeight: FontWeight.w600).fontFamily!: boldBytes,
    GoogleFonts.inter(fontWeight: FontWeight.w700).fontFamily!: boldBytes,
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key)..addFont(Future.value(entry.value));
    await loader.load();
  }
}

void main() {
  for (final orangeStyle in [false, true]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets(
        'KineticBottomNav (${orangeStyle ? "orange" : "default"}) labels stay on one line with no clip at 360 @ ${scale}x',
        (tester) async {
          await _loadSdkFonts();

          await pumpAtScale(
            tester,
            Scaffold(
              body: const SizedBox.expand(),
              bottomNavigationBar: KineticBottomNav(
                currentIndex: 4,
                orangeStyle: orangeStyle,
              ),
            ),
            width: 360,
            height: 640,
            textScale: scale,
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          final navRect = tester.getRect(find.byType(BottomNavigationBar));
          Rect? previousRightRect;
          for (final label in const [
            'Today',
            'Workouts',
            'Nutrition',
            'Cardio',
            'Progress',
          ]) {
            final labelFinder = find.descendant(
              of: find.byType(BottomNavigationBar),
              matching: find.text(label),
            );
            expect(labelFinder, findsOneWidget);
            final rect = tester.getRect(labelFinder);
            expect(rect.left, greaterThanOrEqualTo(navRect.left - 0.5));
            expect(rect.right, lessThanOrEqualTo(navRect.right + 0.5));
            if (previousRightRect != null) {
              expect(rect.left, greaterThanOrEqualTo(previousRightRect.right));
            }
            previousRightRect = rect;
          }
        },
      );
    }
  }

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets(
      'ProfileScreen step goal row and dialog hold at 360x640 @ ${scale}x',
      (tester) async {
        final fakeRepo = FakeProfileRepository(
          const Profile(
            email: 'a@example.com',
            stepGoal: 10000,
            dailyCalorieTarget: 2100,
            dailyProteinTargetG: 160,
            dailyCarbsTargetG: 200,
            dailyFatTargetG: 70,
            onboardingCompleted: true,
          ),
        );

        await pumpAtScale(
          tester,
          Theme(data: AppTheme.darkTheme, child: const ProfileScreen()),
          width: 360,
          height: 640,
          textScale: scale,
          overrides: [profileRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final editBtn = find.byTooltip('Edit step goal');
        await tester.ensureVisible(editBtn);
        await tester.pumpAndSettle();
        expectMinTapTarget(tester, editBtn);

        await tester.tap(editBtn);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        expectMinTapTarget(tester, find.widgetWithText(ElevatedButton, 'Save'));
        expectMinTapTarget(tester, find.widgetWithText(TextButton, 'Cancel'));
        expectMinTapTarget(
          tester,
          find.widgetWithText(TextButton, 'Remove goal'),
        );
      },
    );
  }
}
