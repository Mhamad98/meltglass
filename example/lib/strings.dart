import 'package:flutter/widgets.dart';

/// Everything the app says, in both languages side by side.
///
/// The Kurdish is written for itself, in everyday words, and is not a translation.
class Words extends InheritedWidget {
  const Words({super.key, required this.kurdish, required this.onSwitch, required super.child});

  final bool kurdish;
  final VoidCallback onSwitch;

  static Words of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Words>()!;

  @override
  bool updateShouldNotify(Words old) => kurdish != old.kurdish;

  String _t(String en, String ku) => kurdish ? ku : en;

  /// Kurdish writes its numbers with its own digits.
  String digits(String text) => !kurdish
      ? text
      : text.replaceAllMapped(
          RegExp('[0-9]'),
          (m) => String.fromCharCode(0x0660 + int.parse(m[0]!)),
        );

  String get otherLanguage => _t('کوردی', 'English');
  String get otherLanguageHint => _t('Switch to Kurdish', 'بیگۆڕە بۆ ئینگلیزی');

  // Hero
  String get what => _t(
    'Liquid glass controls for Flutter. They bend what lies behind them, and run when you touch them.',
    'دوگمە و سلایدی شووشەیی بۆ فلەتەر. دەستیان لێ بدە و تاقییان بکەرەوە.',
  );
  String get enter => _t('Slide to step in', 'ڕایبکێشە بۆ دەستپێکردن');
  String get entering => _t('Come in', 'بەخێربێیت');
  String get toy =>
      _t('Drops of glass. Drag them over the letters.', 'دڵۆپی شووشەیی. دەتوانیت بیانجووڵێنیت.');

  // Showcase
  String get home => _t('Back to the start', 'گەڕانەوە بۆ سەرەتا');
  List<String> get scenes => [
    _t('Ticket', 'بلیت'),
    _t('Evening', 'ئێوارە'),
    _t('Publish', 'وێنە'),
    _t('Home', 'ماڵەوە'),
    _t('Make it yours', 'بە دڵی خۆت'),
  ];

  // Ticket
  String get concert => _t('Night\nSwim', 'شەوی\nگۆرانی');
  String get concertLine => _t('Night Swim', 'شەوی گۆرانی');
  String get concertWhat => _t('An open-air concert by the lake', 'لە پارکی شار');
  String get concertWhen =>
      _t('Friday 18 June, 21:00, gate 4', 'هەینی، ١٨ی حوزەیران\nکاتژمێر ٩ی شەو');
  String get price => _t('\$48', '٢٥ هەزار');
  String get buy => _t('Slide to buy', 'ڕایبکێشە بۆ کڕین');
  String get buying => _t('Paying', 'کەمێک چاوەڕێ بە');
  String get bought => _t('Paid', 'کڕدرا');
  String get yours => _t('See you\nat the lake', 'سوپاس،\nچاوەڕێتین');
  String get gate => _t('Gate', 'دەرگا');
  String get row => _t('Row', 'ڕیز');
  String get seat => _t('Seat', 'کورسی');
  String get doors => _t('Doors', 'کات');

  /// When the doors open; in Kurdish simply when it begins.
  String get ticketTime => kurdish ? '9:00' : '20:15';
  String get day => _t('Friday 18 June', 'هەینی، ١٨ی حوزەیران');
  String get wallet => _t('Add to wallet', 'پاشەکەوتی بکە');
  String get addingWallet => _t('Adding', 'پاشەکەوت دەکرێت');
  String get inWallet => _t('In your wallet', 'پاشەکەوت کرا');
  String get backToPoster => _t('Back to the poster', 'گەڕانەوە');
  String get ticketHint => _t(
    'Ticket for Night Swim, Friday 18 June, gate 4, row 7, seat 21',
    'بلیتی شەوی گۆرانی، هەینی ١٨ی حوزەیران، کاتژمێر ٩ی شەو، دەرگای ٤، ڕیزی ٧، کورسی ٢١',
  );

  // Evening
  String clock(bool night) => digits(night ? '22:10' : '18:42');
  String weather(bool night) => night
      ? _t('14° and clear over the Zagros', '١٤ پلە، شەوێکی ئارام')
      : _t('26° and the sun is going down', '٢٦ پلە، ئێوارەیەکی خۆش');
  String get goodNight => _t('Good night', 'شەو باش');
  String get goodMorning => _t('Good morning', 'بەیانی باش');

  // Publish
  List<String> get prints => [
    _t('Low tide', 'وێنەی نوێ'),
    _t('Low light', 'وێنەی شین'),
    _t('High heat', 'وێنەی سوور'),
  ];
  String get printAbout => _t(
    'Five colours, one breath. Left on the sand to cool.',
    'ئەم وێنەیەت بەدڵە؟ بۆ هاوڕێکانتی بنێرە.',
  );
  String get printBy => _t('Poured by Lana Aziz', 'وێنەکێش: لانا عەزیز');
  String get like => _t('Like', 'لایکی بکە');
  String get liked => _t('Liked', 'لایک کرا');
  String get save => _t('Save', 'هەڵیبگرە');
  String get saved => _t('Saved', 'هەڵگیرا');
  String get more => _t('More', 'زیاتر');
  String get less => _t('Less', 'کەمتر');
  String get another => _t('Another print', 'وێنەیەکی تر');
  String get turnPrint => _t('Turn it', 'بیسووڕێنە');
  String get printActions => _t('The print', 'وێنەکە');
  String get offline => _t('No network', 'ئینتەرنێت نییە');
  String get share => _t('Share', 'بینێرە');
  String get sharing => _t('Sharing', 'دەنێردرێت');
  String get shared => _t('Shared', 'نێردرا');
  String get shareFailed => _t('No network. Try again', 'نەنێردرا، دووبارەی بکەرەوە');

  // Home
  List<String> get rooms => [
    _t('Bedroom', 'ژوورەکەم'),
    _t('Kitchen', 'چێشتخانە'),
    _t('Living room', 'ژووری میوان'),
  ];
  String get allRooms => _t('Rooms', 'ژوورەکان');
  String get lamp => _t('Lamp', 'گڵۆپ');
  String lampIs(bool on) =>
      on ? _t('The lamp is on', 'گڵۆپەکە داگیرساوە') : _t('The lamp is off', 'گڵۆپەکە کوژاوەتەوە');
  String get light => _t('Light', 'ڕووناکی');
  String percent(double share) =>
      kurdish ? '${digits('${(share * 100).round()}')}٪' : '${(share * 100).round()}%';
  String get search => _t('Search', 'گەڕان');
  String get findRoom => _t('Find a room', 'بۆ ژوورێک بگەڕێ');
  String get clear => _t('Clear', 'سڕینەوە');
  String get news => _t('Messages', 'ئاگادارییەکان');
  String get doorOpen => _t('The front door is open.', 'دەرگاکە کراوەیە.');
  String get shutDoor => _t('Close it', 'دایبخە');
  String get doorShut => _t('The door is closed', 'دەرگاکە داخرا');
  String get openDoor => _t('Open it', 'بیکەرەوە');
  String get noNews => _t('Nothing new.', 'هیچ شتێکی نوێ نییە.');

  // Make it yours
  String get maker => _t('Make it yours', 'بە دڵی خۆت');
  String get kind => _t('Control', 'جۆر');
  String get slide => _t('Slide', 'سلاید');
  String get button => _t('Button', 'دوگمە');
  String get group => _t('Group', 'کۆمەڵە');
  String get size => _t('Size', 'قەبارە');
  String get colour => _t('Colour', 'ڕەنگ');
  List<String> get colours => [
    _t('Clear', 'بێ ڕەنگ'),
    _t('Vermilion', 'سوور'),
    _t('Cobalt', 'شین'),
    _t('Bottle green', 'سەوز'),
    _t('Marigold', 'زەرد'),
  ];
  String get makerSlide => _t('Slide to send', 'ڕایبکێشە بۆ ناردن');
  String get makerButton => _t('Send', 'ناردن');
  String get copy => _t('Copy', 'کۆپی');
  String get copied => _t('Copied', 'کۆپی کرا');
}
