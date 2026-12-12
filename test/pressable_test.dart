import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maku/ui/ui.dart';

void main() {
  // A held click fires the outer row's tap-down first; that must not rebuild the
  // inner button and hand it the click.
  testWidgets('held click on a button inside a Pressable row hits the button', (tester) async {
    var row = 0, inner = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: ContextMenu(
                items: (c) => [],
                child: Pressable(
                  onTap: () => row++,
                  builder: (c, h) => Row(
                    children: [
                      const Expanded(child: SizedBox(height: 80)),
                      Column(
                        children: [
                          IconBtn(Icons.check, hint: 'Mark', onTap: () => inner++),
                          IconBtn(Icons.info, hint: 'i', onTap: () {}),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: Offset.zero);
    await g.moveTo(tester.getCenter(find.byIcon(Icons.check)));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await g.down(tester.getCenter(find.byIcon(Icons.check)));
    await tester.pump(const Duration(milliseconds: 150));
    await g.up();
    await tester.pumpAndSettle();
    expect(inner, 1);
    expect(row, 0);
  });
}
