import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitllm/features/dashboard/presentation/dashboard_screen.dart';

/// The summary cards used to sit in a `CrossAxisAlignment.start` Column, so on
/// mobile each one shrank to the width of its own text and left a wide empty
/// gutter down the right of the screen.
void main() {
  Future<Size> cardSize(WidgetTester tester, Size screen) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: DashboardSummaryCards(
              totalExpense: 0,
              totalOwed: 0,
              totalOwe: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    return tester.getSize(find.byKey(const ValueKey('summary-card-0')));
  }

  testWidgets('summary cards fill the width on mobile', (tester) async {
    const screenWidth = 390.0;
    final size = await cardSize(tester, const Size(screenWidth, 844));
    // 16pt of horizontal padding on each side.
    expect(size.width, screenWidth - 32);
  });

  testWidgets('summary cards sit side by side on desktop', (tester) async {
    const screenWidth = 1440.0;
    final size = await cardSize(tester, const Size(screenWidth, 900));
    // Three across, sharing 24pt of inter-card gaps inside the padded area.
    expect(size.width, closeTo((screenWidth - 32 - 24) / 3, 0.5));
  });
}
