import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:meditation_timer/main.dart';

Finder _volumeCard() => find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_VolumeCard',
    );

Finder _volumeIcon(String assetName) => find.byWidgetPredicate(
      (w) =>
          w is SvgPicture &&
          (w.bytesLoader as SvgAssetLoader).assetName == assetName,
    );

void main() {
  testWidgets('volume supports 0..10 and swaps icon at zero', (tester) async {
    await tester.pumpWidget(const MeditationTimerApp());
    await tester.pump();
    // Ложное переполнение шапки из-за метрик тестового шрифта (Ahem) — снимаем.
    tester.takeException();

    expect(
      find.descendant(of: _volumeCard(), matching: find.text('4')),
      findsOneWidget,
    );

    final rect = tester.getRect(_volumeCard());
    final trackX = rect.left + 25.5;

    await tester.tapAt(Offset(trackX, rect.top + 52 + 239 - 2));
    await tester.pump();
    expect(
      find.descendant(of: _volumeCard(), matching: find.text('0')),
      findsOneWidget,
    );
    expect(_volumeIcon('assets/images/volume_muted.svg'), findsOneWidget);

    await tester.tapAt(Offset(trackX, rect.top + 53));
    await tester.pump();
    expect(
      find.descendant(of: _volumeCard(), matching: find.text('10')),
      findsOneWidget,
    );
    expect(_volumeIcon('assets/images/volume_icon.svg'), findsOneWidget);
  });
}
