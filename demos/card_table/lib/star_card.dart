import 'package:flutter/widgets.dart';

const cardSize = Size(124, 164);
const cardRadius = BorderRadius.all(Radius.circular(13));

enum StarCard {
  beacon('北の灯', Color(0xff90e9eb), [
    Offset(.16, .79),
    Offset(.37, .53),
    Offset(.63, .57),
    Offset(.85, .22),
  ]),
  dawn('薄明', Color(0xffffc58e), [
    Offset(.14, .68),
    Offset(.33, .35),
    Offset(.50, .23),
    Offset(.67, .35),
    Offset(.87, .68),
  ]),
  ring('環光', Color(0xffc0b3ff), [
    Offset(.48, .19),
    Offset(.81, .38),
    Offset(.69, .72),
    Offset(.31, .75),
    Offset(.18, .42),
    Offset(.48, .19),
  ]),
  nebula('星雲', Color(0xfff0a9ce), [
    Offset(.17, .53),
    Offset(.36, .25),
    Offset(.63, .38),
    Offset(.49, .66),
    Offset(.82, .77),
  ]),
  voyage('夜航', Color(0xff9dc4ff), [
    Offset(.18, .37),
    Offset(.39, .68),
    Offset(.57, .46),
    Offset(.78, .64),
    Offset(.90, .28),
  ]),
  afterglow('残光', Color(0xffcfeaa7), [
    Offset(.15, .69),
    Offset(.37, .43),
    Offset(.59, .67),
    Offset(.75, .39),
    Offset(.87, .20),
  ]);

  const StarCard(this.title, this.tint, this.stars);
  final String title;
  final Color tint;
  final List<Offset> stars;
}

class StarCardFace extends StatelessWidget {
  const StarCardFace({super.key, required this.card});

  final StarCard card;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: cardSize,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: cardRadius,
        border: Border.all(color: card.tint.withValues(alpha: .55)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              card.tint.withValues(alpha: .15),
              const Color(0xff142039),
            ),
            const Color(0xff131b2e),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 13, 13, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: CustomPaint(painter: _StarChart(card))),
            const SizedBox(height: 7),
            Text(
              card.title,
              style: TextStyle(
                inherit: false,
                color: card.tint,
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _StarChart extends CustomPainter {
  const _StarChart(this.card);

  final StarCard card;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = Rect.fromLTWH(0, 0, size.width, size.height);
    final ring = Paint()
      ..color = card.tint.withValues(alpha: .20)
      ..style = PaintingStyle.stroke;
    final radius = size.shortestSide / 2;
    canvas.drawCircle(frame.center, radius * .86, ring);
    canvas.drawCircle(frame.center, radius * .55, ring);
    final faint = Paint()..color = card.tint.withValues(alpha: .28);
    for (final dot in const [
      Offset(.11, .23),
      Offset(.41, .13),
      Offset(.77, .18),
      Offset(.11, .76),
      Offset(.33, .86),
      Offset(.76, .89),
      Offset(.91, .47),
    ]) {
      canvas.drawCircle(
        Offset(dot.dx * size.width, dot.dy * size.height),
        1,
        faint,
      );
    }
    final points = [
      for (final star in card.stars)
        Offset(star.dx * size.width, star.dy * size.height),
    ];
    final line = Paint()
      ..color = card.tint.withValues(alpha: .68)
      ..strokeWidth = 1.25;
    for (var index = 1; index < points.length; index++) {
      canvas.drawLine(points[index - 1], points[index], line);
    }
    final light = Paint()..color = card.tint;
    final halo = Paint()..color = card.tint.withValues(alpha: .22);
    for (final point in points) {
      canvas.drawCircle(point, 5, halo);
      canvas.drawCircle(point, 2.6, light);
    }
  }

  @override
  bool shouldRepaint(_StarChart oldDelegate) => oldDelegate.card != card;
}
