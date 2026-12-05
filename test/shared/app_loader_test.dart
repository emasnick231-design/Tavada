import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/shared/widgets/widgets.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets('AppLoader animates and announces itself', (tester) async {
    await tester.pumpWidget(_wrap(const AppLoader()));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AppLoader), findsOneWidget);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('sizes have fixed extents so layout never shifts', (
    tester,
  ) async {
    for (final size in AppLoaderSize.values) {
      await tester.pumpWidget(_wrap(AppLoader(size: size)));
      expect(tester.getSize(find.byType(CustomPaint).last), size.extent);
    }
  });

  testWidgets('reduced motion and determinate modes render', (tester) async {
    await tester.pumpWidget(_wrap(const AppLoader(), reduceMotion: true));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(_wrap(const AppLoader(value: 0.5)));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading AppButton shows the bubble loader', (tester) async {
    await tester.pumpWidget(
      _wrap(AppButton(label: 'Pay', onPressed: () {}, isLoading: true)),
    );
    await tester.pump(AppDurations.normal);
    expect(find.byType(AppLoader), findsOneWidget);
    expect(find.text('Pay'), findsNothing);
  });

  testWidgets('AppRefreshIndicator triggers onRefresh on pull', (
    tester,
  ) async {
    var refreshed = 0;
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          height: 600,
          child: AppRefreshIndicator(
            onRefresh: () async => refreshed++,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [SizedBox(height: 1000, child: Text('row'))],
            ),
          ),
        ),
      ),
    );
    await tester.fling(find.text('row'), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(refreshed, 1);
  });
}
