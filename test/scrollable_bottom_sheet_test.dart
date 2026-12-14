import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tapped_bottom_sheet/scrollable_bottom_sheet.dart';

const _minHeight = 100.0;
const _maxHeight = 500.0;
const _snapHeight = 300.0;

Widget _buildSheet() {
  return MaterialApp(
    home: Align(
      alignment: Alignment.bottomCenter,
      child: ScrollableBottomSheet(
        minHeight: _minHeight,
        maxHeight: _maxHeight,
        initialPosition: _snapHeight,
        snapPositions: const [_snapHeight],
        borderRadiusTop: 0,
        borderColor: Colors.transparent,
        backgroundColor: Colors.white,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          children: const [SizedBox(height: 1000)],
        ),
      ),
    ),
  );
}

double _sheetHeight(WidgetTester tester) {
  final state = tester.state<ScrollableBottomSheetState>(
    find.byType(ScrollableBottomSheet),
  );
  return state.sizeTween.transform(state.animationValue);
}

void main() {
  testWidgets(
    'restores the position when the pointer is cancelled (e.g. iOS home swipe)',
    (tester) async {
      await tester.pumpWidget(_buildSheet());
      expect(_sheetHeight(tester), _snapHeight);

      final bottomOfSheet = tester.getBottomLeft(
            find.byType(ScrollableBottomSheet),
          ) +
          const Offset(50, -2);

      final gesture = await tester.startGesture(bottomOfSheet);
      await gesture.moveBy(const Offset(0, -10));
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump();
      expect(_sheetHeight(tester), _snapHeight + 20);

      await gesture.cancel();
      await tester.pumpAndSettle();

      expect(_sheetHeight(tester), _snapHeight);
    },
  );

  testWidgets('a regular drag still moves the sheet', (
    tester,
  ) async {
    await tester.pumpWidget(_buildSheet());

    final center = tester.getCenter(find.byType(ScrollableBottomSheet));

    final gesture = await tester.startGesture(center);
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(_sheetHeight(tester), _maxHeight);
  });
}
