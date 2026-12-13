import 'package:material_ui/material_ui.dart';

const mapSize = Size(960, 640);
const markerSize = Size(52, 52);

enum Place {
  park(
    'くすのき公園',
    '緑地',
    '川から離れた木陰の広場。園路から水辺の散策路につながります。',
    Offset(211, 190),
    Icons.park_outlined,
    Color(0xff275d48),
  ),
  bridge(
    'アーチ橋',
    '橋',
    '両岸を歩いて渡れる橋。欄干から上下流の散策路を見渡せます。',
    Offset(574, 300),
    Icons.architecture_outlined,
    Color(0xff63548d),
  ),
  deck(
    '水鳥デッキ',
    '観察地点',
    '水面のすぐ近くまで張り出した観察台。川の流れと水鳥を眺められます。',
    Offset(650, 182),
    Icons.visibility_outlined,
    Color(0xff225e78),
  ),
  garden(
    '南の草地',
    '緑地',
    '南岸のひらけた草地。川に沿ってアーチ橋まで歩けます。',
    Offset(690, 477),
    Icons.grass_outlined,
    Color(0xff50713b),
  ),
  landing(
    '旧船着き場',
    '水辺',
    '石段が残る水辺の休憩地点。遊歩道から川の曲がり角を見下ろせます。',
    Offset(371, 473),
    Icons.water_outlined,
    Color(0xff8b4c32),
  );

  const Place(
    this.title,
    this.kind,
    this.description,
    this.point,
    this.icon,
    this.color,
  );

  final String title;
  final String kind;
  final String description;
  final Offset point;
  final IconData icon;
  final Color color;
}

class MapArtwork extends StatelessWidget {
  const MapArtwork({super.key});

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: mapSize,
    child: const Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _MapPainter()),
        Positioned(left: 90, top: 87, child: _MapLabel('くすのき公園')),
        Positioned(left: 688, top: 103, child: _MapLabel('東の水辺')),
        Positioned(left: 151, top: 366, child: _MapLabel('旧市街')),
        Positioned(left: 725, top: 541, child: _MapLabel('南の草地')),
        Positioned(left: 469, top: 397, child: _MapLabel('みずき川', water: true)),
        Positioned(right: 29, top: 26, child: _NorthArrow()),
      ],
    ),
  );
}

class _MapLabel extends StatelessWidget {
  const _MapLabel(this.text, {this.water = false});

  final String text;
  final bool water;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      inherit: false,
      fontSize: 15,
      fontWeight: FontWeight.w700,
      letterSpacing: 1,
      color: water ? const Color(0xff245c72) : const Color(0xff506655),
    ),
  );
}

class _NorthArrow extends StatelessWidget {
  const _NorthArrow();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Text(
        'N',
        style: TextStyle(
          inherit: false,
          color: Color(0xff405549),
          fontSize: 13,
        ),
      ),
      Icon(Icons.navigation, size: 24, color: Color(0xff405549)),
    ],
  );
}

class PlaceMarker extends StatelessWidget {
  const PlaceMarker({super.key, required this.place, this.active = false});

  final Place place;
  final bool active;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: active ? 44 : 40,
      height: active ? 44 : 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active ? const Color(0xff163f36) : place.color,
        border: Border.all(
          color: active ? const Color(0xffffda87) : Colors.white,
          width: active ? 3 : 2,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x490f2925),
            blurRadius: 5,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Icon(place.icon, size: 21, color: Colors.white),
    ),
  );
}

class _MapPainter extends CustomPainter {
  const _MapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()..color = const Color(0xffeae9d9);
    canvas.drawRect(Offset.zero & size, background);
    final block = Paint();
    for (var row = 0; row < 8; row++) {
      for (var column = 0; column < 13; column++) {
        final x = column * 79.0 - 16;
        final y = row * 86.0 - 10;
        final rect = Rect.fromLTWH(x + 7, y + 7, 62, 66);
        block.color = (row * 7 + column * 11) % 5 < 2
            ? const Color(0xffe1ded0)
            : const Color(0xffe6e2d2);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(5)),
          block,
        );
      }
    }

    final green = Paint()..color = const Color(0xffcadcc3);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(62, 66, 302, 191),
        const Radius.circular(34),
      ),
      green,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(614, 399, 243, 194),
        const Radius.circular(36),
      ),
      green,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(660, 76, 169, 148),
        const Radius.circular(35),
      ),
      green,
    );

    final trees = Paint()..color = const Color(0xffb3ccb0);
    for (final park in const [
      Rect.fromLTWH(86, 111, 249, 111),
      Rect.fromLTWH(644, 430, 188, 130),
    ]) {
      for (var i = 0; i < 48; i++) {
        final x = park.left + (i * 37 % 97) / 97 * park.width;
        final y = park.top + (i * 53 % 91) / 91 * park.height;
        canvas.drawCircle(Offset(x, y), 4 + (i % 3).toDouble(), trees);
      }
    }

    Path road(List<Offset> points) => Path()..addPolygon(points, false);
    final mainRoads = [
      road(const [
        Offset(-30, 312),
        Offset(238, 303),
        Offset(421, 297),
        Offset(820, 304),
        Offset(986, 283),
      ]),
      road(const [
        Offset(104, -10),
        Offset(111, 127),
        Offset(117, 269),
        Offset(136, 450),
        Offset(202, 661),
      ]),
      road(const [
        Offset(846, -10),
        Offset(802, 135),
        Offset(819, 257),
        Offset(888, 470),
        Offset(895, 660),
      ]),
      road(const [
        Offset(-24, 492),
        Offset(115, 477),
        Offset(325, 459),
        Offset(557, 488),
        Offset(760, 509),
        Offset(983, 485),
      ]),
    ];
    for (final path in mainRoads) {
      _line(canvas, path, const Color(0xffd0cabb), 21);
      _line(canvas, path, const Color(0xfffffcf1), 16);
    }

    final river = Path()
      ..moveTo(575, -55)
      ..cubicTo(537, 49, 674, 113, 635, 202)
      ..cubicTo(602, 284, 503, 275, 483, 367)
      ..cubicTo(463, 455, 535, 497, 459, 566)
      ..quadraticBezierTo(410, 613, 396, 678);
    _line(canvas, river, const Color(0xff91bdb7), 113);
    _line(canvas, river, const Color(0xffa8d3d9), 102);
    _line(canvas, river, const Color(0xffb6dce2), 61);

    final walking = Path()
      ..moveTo(689, 70)
      ..cubicTo(735, 175, 671, 252, 605, 292)
      ..cubicTo(546, 333, 524, 377, 548, 458)
      ..cubicTo(570, 539, 547, 567, 498, 607);
    for (final metric in walking.computeMetrics()) {
      for (var i = 0.0; i < metric.length; i += 13) {
        _line(
          canvas,
          metric.extractPath(i, (i + 6).clamp(0.0, metric.length).toDouble()),
          const Color(0xff638b6f),
          2.5,
        );
      }
    }

    for (final bridge in [
      road(const [Offset(462, 298), Offset(659, 301)]),
      road(const [Offset(409, 472), Offset(574, 494)]),
    ]) {
      _line(canvas, bridge, const Color(0xffa58f77), 15);
      _line(canvas, bridge, const Color(0xfff8ebcf), 10);
    }
  }

  void _line(Canvas canvas, Path path, Color color, double width) {
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) => false;
}
