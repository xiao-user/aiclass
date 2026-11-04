// GENERATED FILE. DO NOT EDIT. Run npm run generate in tools/colors.
// Radix Colors 3.0.0 (MIT); custom Blue via the official Radix generator.
// Custom Green: user-provided Lime scales from tools/colors/overrides/green.css.
// Upstream: 402e749613ab2e7ab7139c65b0029842b0360f07
// CSS sRGB converted to Flutter AARRGGBB, including theme-specific Alpha.
import 'dart:ui' show Brightness, Color;

/// A Radix scale has twelve semantic steps, not equal brightness intervals.
/// Only design-system code should use raw steps; features use semantic roles.
final class RadixScale {
  const RadixScale._(this.values);

  /// Ordered steps 1–12. Generated const lists are immutable.
  final List<Color> values;

  /// One-based indexing, matching Radix's documented step numbers.
  Color operator [](int step) {
    RangeError.checkValueInInterval(step, 1, 12, 'step');
    return values[step - 1];
  }

  Color get step1 => values[0];
  Color get step2 => values[1];
  Color get step3 => values[2];
  Color get step4 => values[3];
  Color get step5 => values[4];
  Color get step6 => values[5];
  Color get step7 => values[6];
  Color get step8 => values[7];
  Color get step9 => values[8];
  Color get step10 => values[9];
  Color get step11 => values[10];
  Color get step12 => values[11];
}

/// One appearance of the eight approved color families, solid and Alpha.
final class RadixThemePalette {
  const RadixThemePalette({
    required this.gray,
    required this.grayAlpha,
    required this.red,
    required this.redAlpha,
    required this.purple,
    required this.purpleAlpha,
    required this.blue,
    required this.blueAlpha,
    required this.green,
    required this.greenAlpha,
    required this.orange,
    required this.orangeAlpha,
    required this.amber,
    required this.amberAlpha,
    required this.mint,
    required this.mintAlpha,
  });

  final RadixScale gray;
  final RadixScale grayAlpha;
  final RadixScale red;
  final RadixScale redAlpha;
  final RadixScale purple;
  final RadixScale purpleAlpha;
  final RadixScale blue;
  final RadixScale blueAlpha;
  final RadixScale green;
  final RadixScale greenAlpha;
  final RadixScale orange;
  final RadixScale orangeAlpha;
  final RadixScale amber;
  final RadixScale amberAlpha;
  final RadixScale mint;
  final RadixScale mintAlpha;
}

/// Const-friendly raw tokens for the light appearance. Design system only.
abstract final class AppRadixLight {
  static const gray1 = Color(0xFFFCFCFC);
  static const gray2 = Color(0xFFF9F9F9);
  static const gray3 = Color(0xFFF0F0F0);
  static const gray4 = Color(0xFFE8E8E8);
  static const gray5 = Color(0xFFE0E0E0);
  static const gray6 = Color(0xFFD9D9D9);
  static const gray7 = Color(0xFFCECECE);
  static const gray8 = Color(0xFFBBBBBB);
  static const gray9 = Color(0xFF8D8D8D);
  static const gray10 = Color(0xFF838383);
  static const gray11 = Color(0xFF646464);
  static const gray12 = Color(0xFF202020);
  static const grayA1 = Color(0x03000000);
  static const grayA2 = Color(0x06000000);
  static const grayA3 = Color(0x0F000000);
  static const grayA4 = Color(0x17000000);
  static const grayA5 = Color(0x1F000000);
  static const grayA6 = Color(0x26000000);
  static const grayA7 = Color(0x31000000);
  static const grayA8 = Color(0x44000000);
  static const grayA9 = Color(0x72000000);
  static const grayA10 = Color(0x7C000000);
  static const grayA11 = Color(0x9B000000);
  static const grayA12 = Color(0xDF000000);
  static const red1 = Color(0xFFFFFCFC);
  static const red2 = Color(0xFFFFF7F7);
  static const red3 = Color(0xFFFEEBEC);
  static const red4 = Color(0xFFFFDBDC);
  static const red5 = Color(0xFFFFCDCE);
  static const red6 = Color(0xFFFDBDBE);
  static const red7 = Color(0xFFF4A9AA);
  static const red8 = Color(0xFFEB8E90);
  static const red9 = Color(0xFFE5484D);
  static const red10 = Color(0xFFDC3E42);
  static const red11 = Color(0xFFCE2C31);
  static const red12 = Color(0xFF641723);
  static const redA1 = Color(0x03FF0000);
  static const redA2 = Color(0x08FF0000);
  static const redA3 = Color(0x14F3000D);
  static const redA4 = Color(0x24FF0008);
  static const redA5 = Color(0x32FF0006);
  static const redA6 = Color(0x42F80004);
  static const redA7 = Color(0x56DF0003);
  static const redA8 = Color(0x71D20005);
  static const redA9 = Color(0xB7DB0007);
  static const redA10 = Color(0xC1D10005);
  static const redA11 = Color(0xD3C40006);
  static const redA12 = Color(0xE855000D);
  static const purple1 = Color(0xFFFEFCFE);
  static const purple2 = Color(0xFFFBF7FE);
  static const purple3 = Color(0xFFF7EDFE);
  static const purple4 = Color(0xFFF2E2FC);
  static const purple5 = Color(0xFFEAD5F9);
  static const purple6 = Color(0xFFE0C4F4);
  static const purple7 = Color(0xFFD1AFEC);
  static const purple8 = Color(0xFFBE93E4);
  static const purple9 = Color(0xFF8E4EC6);
  static const purple10 = Color(0xFF8347B9);
  static const purple11 = Color(0xFF8145B5);
  static const purple12 = Color(0xFF402060);
  static const purpleA1 = Color(0x03AA00AA);
  static const purpleA2 = Color(0x088000E0);
  static const purpleA3 = Color(0x128E00F1);
  static const purpleA4 = Color(0x1D8D00E5);
  static const purpleA5 = Color(0x2A8000DB);
  static const purpleA6 = Color(0x3B7A01D0);
  static const purpleA7 = Color(0x506D00C3);
  static const purpleA8 = Color(0x6C6600C0);
  static const purpleA9 = Color(0xB15C00AD);
  static const purpleA10 = Color(0xB853009E);
  static const purpleA11 = Color(0xBA52009A);
  static const purpleA12 = Color(0xDF250049);
  static const blue1 = Color(0xFFFAFDFF);
  static const blue2 = Color(0xFFF2FAFF);
  static const blue3 = Color(0xFFE3F5FF);
  static const blue4 = Color(0xFFCEF0FF);
  static const blue5 = Color(0xFFB7E8FF);
  static const blue6 = Color(0xFF9CDBFF);
  static const blue7 = Color(0xFF76CBFF);
  static const blue8 = Color(0xFF27B5FC);
  static const blue9 = Color(0xFF1CB0F6);
  static const blue10 = Color(0xFF00A4EA);
  static const blue11 = Color(0xFF007DBE);
  static const blue12 = Color(0xFF00395E);
  static const blueA1 = Color(0x050099FF);
  static const blueA2 = Color(0x0D009DFF);
  static const blueA3 = Color(0x1C00A4FF);
  static const blueA4 = Color(0x3100B1FF);
  static const blueA5 = Color(0x4800AEFF);
  static const blueA6 = Color(0x6300A3FF);
  static const blueA7 = Color(0x89009FFF);
  static const blueA8 = Color(0xD800A8FC);
  static const blueA9 = Color(0xE300A6F5);
  static const blueA10 = Color(0xFF00A4EA);
  static const blueA11 = Color(0xFF007DBE);
  static const blueA12 = Color(0xFF00395E);
  static const green1 = Color(0xFFFAFEF9);
  static const green2 = Color(0xFFF4FCF1);
  static const green3 = Color(0xFFDBFED0);
  static const green4 = Color(0xFFC4FBB1);
  static const green5 = Color(0xFFAEF495);
  static const green6 = Color(0xFF98E879);
  static const green7 = Color(0xFF7CD757);
  static const green8 = Color(0xFF4FC400);
  static const green9 = Color(0xFF58CC02);
  static const green10 = Color(0xFF4CC000);
  static const green11 = Color(0xFF268600);
  static const green12 = Color(0xFF1E460B);
  static const greenA1 = Color(0x062BD500);
  static const greenA2 = Color(0x0E37C900);
  static const greenA3 = Color(0x2F3CFA00);
  static const greenA4 = Color(0x4E3FF200);
  static const greenA5 = Color(0x6A3DE501);
  static const greenA6 = Color(0x863BD400);
  static const greenA7 = Color(0xA838C300);
  static const greenA8 = Color(0xFF4FC400);
  static const greenA9 = Color(0xFD57CC00);
  static const greenA10 = Color(0xFF4CC000);
  static const greenA11 = Color(0xFF268600);
  static const greenA12 = Color(0xF4143E00);
  static const orange1 = Color(0xFFFEFCFB);
  static const orange2 = Color(0xFFFFF7ED);
  static const orange3 = Color(0xFFFFEFD6);
  static const orange4 = Color(0xFFFFDFB5);
  static const orange5 = Color(0xFFFFD19A);
  static const orange6 = Color(0xFFFFC182);
  static const orange7 = Color(0xFFF5AE73);
  static const orange8 = Color(0xFFEC9455);
  static const orange9 = Color(0xFFF76B15);
  static const orange10 = Color(0xFFEF5F00);
  static const orange11 = Color(0xFFCC4E00);
  static const orange12 = Color(0xFF582D1D);
  static const orangeA1 = Color(0x04C04000);
  static const orangeA2 = Color(0x12FF8E00);
  static const orangeA3 = Color(0x29FF9C00);
  static const orangeA4 = Color(0x4AFF9101);
  static const orangeA5 = Color(0x65FF8B00);
  static const orangeA6 = Color(0x7DFF8100);
  static const orangeA7 = Color(0x8CED6C00);
  static const orangeA8 = Color(0xAAE35F00);
  static const orangeA9 = Color(0xEAF65E00);
  static const orangeA10 = Color(0xFFEF5F00);
  static const orangeA11 = Color(0xFFCC4E00);
  static const orangeA12 = Color(0xE2431200);
  static const amber1 = Color(0xFFFEFDFB);
  static const amber2 = Color(0xFFFEFBE9);
  static const amber3 = Color(0xFFFFF7C2);
  static const amber4 = Color(0xFFFFEE9C);
  static const amber5 = Color(0xFFFBE577);
  static const amber6 = Color(0xFFF3D673);
  static const amber7 = Color(0xFFE9C162);
  static const amber8 = Color(0xFFE2A336);
  static const amber9 = Color(0xFFFFC53D);
  static const amber10 = Color(0xFFFFBA18);
  static const amber11 = Color(0xFFAB6400);
  static const amber12 = Color(0xFF4F3422);
  static const amberA1 = Color(0x04C08000);
  static const amberA2 = Color(0x16F4D100);
  static const amberA3 = Color(0x3DFFDE00);
  static const amberA4 = Color(0x63FFD400);
  static const amberA5 = Color(0x88F8CF00);
  static const amberA6 = Color(0x8CEAB500);
  static const amberA7 = Color(0x9DDC9B00);
  static const amberA8 = Color(0xC9DA8A00);
  static const amberA9 = Color(0xC2FFB300);
  static const amberA10 = Color(0xE7FFB300);
  static const amberA11 = Color(0xFFAB6400);
  static const amberA12 = Color(0xDD341500);
  static const mint1 = Color(0xFFF9FEFD);
  static const mint2 = Color(0xFFF2FBF9);
  static const mint3 = Color(0xFFDDF9F2);
  static const mint4 = Color(0xFFC8F4E9);
  static const mint5 = Color(0xFFB3ECDE);
  static const mint6 = Color(0xFF9CE0D0);
  static const mint7 = Color(0xFF7ECFBD);
  static const mint8 = Color(0xFF4CBBA5);
  static const mint9 = Color(0xFF86EAD4);
  static const mint10 = Color(0xFF7DE0CB);
  static const mint11 = Color(0xFF027864);
  static const mint12 = Color(0xFF16433C);
  static const mintA1 = Color(0x0600D5AA);
  static const mintA2 = Color(0x0D00B18A);
  static const mintA3 = Color(0x2200D29E);
  static const mintA4 = Color(0x3700CC99);
  static const mintA5 = Color(0x4C00C091);
  static const mintA6 = Color(0x6300B086);
  static const mintA7 = Color(0x8100A17D);
  static const mintA8 = Color(0xB3009E7F);
  static const mintA9 = Color(0x7900D3A5);
  static const mintA10 = Color(0x8200C399);
  static const mintA11 = Color(0xFD007763);
  static const mintA12 = Color(0xE900312A);
}

/// Const-friendly raw tokens for the dark appearance. Design system only.
abstract final class AppRadixDark {
  static const gray1 = Color(0xFF111111);
  static const gray2 = Color(0xFF191919);
  static const gray3 = Color(0xFF222222);
  static const gray4 = Color(0xFF2A2A2A);
  static const gray5 = Color(0xFF313131);
  static const gray6 = Color(0xFF3A3A3A);
  static const gray7 = Color(0xFF484848);
  static const gray8 = Color(0xFF606060);
  static const gray9 = Color(0xFF6E6E6E);
  static const gray10 = Color(0xFF7B7B7B);
  static const gray11 = Color(0xFFB4B4B4);
  static const gray12 = Color(0xFFEEEEEE);
  static const grayA1 = Color(0x00000000);
  static const grayA2 = Color(0x09FFFFFF);
  static const grayA3 = Color(0x12FFFFFF);
  static const grayA4 = Color(0x1BFFFFFF);
  static const grayA5 = Color(0x22FFFFFF);
  static const grayA6 = Color(0x2CFFFFFF);
  static const grayA7 = Color(0x3BFFFFFF);
  static const grayA8 = Color(0x55FFFFFF);
  static const grayA9 = Color(0x64FFFFFF);
  static const grayA10 = Color(0x72FFFFFF);
  static const grayA11 = Color(0xAFFFFFFF);
  static const grayA12 = Color(0xEDFFFFFF);
  static const red1 = Color(0xFF191111);
  static const red2 = Color(0xFF201314);
  static const red3 = Color(0xFF3B1219);
  static const red4 = Color(0xFF500F1C);
  static const red5 = Color(0xFF611623);
  static const red6 = Color(0xFF72232D);
  static const red7 = Color(0xFF8C333A);
  static const red8 = Color(0xFFB54548);
  static const red9 = Color(0xFFE5484D);
  static const red10 = Color(0xFFEC5D5E);
  static const red11 = Color(0xFFFF9592);
  static const red12 = Color(0xFFFFD1D9);
  static const redA1 = Color(0x09F41212);
  static const redA2 = Color(0x11F22F3E);
  static const redA3 = Color(0x2DFF173F);
  static const redA4 = Color(0x44FE0A3B);
  static const redA5 = Color(0x56FF2047);
  static const redA6 = Color(0x68FF3E56);
  static const redA7 = Color(0x84FF5361);
  static const redA8 = Color(0xB0FF5D61);
  static const redA9 = Color(0xE4FE4E54);
  static const redA10 = Color(0xEBFF6465);
  static const redA11 = Color(0xFFFF9592);
  static const redA12 = Color(0xFFFFD1D9);
  static const purple1 = Color(0xFF18111B);
  static const purple2 = Color(0xFF1E1523);
  static const purple3 = Color(0xFF301C3B);
  static const purple4 = Color(0xFF3D224E);
  static const purple5 = Color(0xFF48295C);
  static const purple6 = Color(0xFF54346B);
  static const purple7 = Color(0xFF664282);
  static const purple8 = Color(0xFF8457AA);
  static const purple9 = Color(0xFF8E4EC6);
  static const purple10 = Color(0xFF9A5CD0);
  static const purple11 = Color(0xFFD19DFF);
  static const purple12 = Color(0xFFECD9FA);
  static const purpleA1 = Color(0x0BB412F9);
  static const purpleA2 = Color(0x14B744F7);
  static const purpleA3 = Color(0x2DC150FF);
  static const purpleA4 = Color(0x42BB53FD);
  static const purpleA5 = Color(0x51BE5CFD);
  static const purpleA6 = Color(0x61C16DFD);
  static const purpleA7 = Color(0x7AC378FD);
  static const purpleA8 = Color(0xA4C47EFF);
  static const purpleA9 = Color(0xC2B661FF);
  static const purpleA10 = Color(0xCDBC6FFF);
  static const purpleA11 = Color(0xFFD19DFF);
  static const purpleA12 = Color(0xFAF1DDFF);
  static const blue1 = Color(0xFF07131A);
  static const blue2 = Color(0xFF0D1A23);
  static const blue3 = Color(0xFF012A40);
  static const blue4 = Color(0xFF003657);
  static const blue5 = Color(0xFF004369);
  static const blue6 = Color(0xFF00527A);
  static const blue7 = Color(0xFF006491);
  static const blue8 = Color(0xFF007AB0);
  static const blue9 = Color(0xFF1CB0F6);
  static const blue10 = Color(0xFF00A4EA);
  static const blue11 = Color(0xFF59C2FE);
  static const blue12 = Color(0xFFBEE7FF);
  static const blueA1 = Color(0x0A0045F7);
  static const blueA2 = Color(0x140084F7);
  static const blueA3 = Color(0x33008EFC);
  static const blueA4 = Color(0x4B008FFF);
  static const blueA5 = Color(0x5F0097FD);
  static const blueA6 = Color(0x7100A4FE);
  static const blueA7 = Color(0x8A00AAFE);
  static const blueA8 = Color(0xAB00ADFE);
  static const blueA9 = Color(0xF61CB5FE);
  static const blueA10 = Color(0xE900B2FF);
  static const blueA11 = Color(0xFE59C3FF);
  static const blueA12 = Color(0xFFBEE7FF);
  static const green1 = Color(0xFF0D130B);
  static const green2 = Color(0xFF131B11);
  static const green3 = Color(0xFF192C12);
  static const green4 = Color(0xFF1C3B0E);
  static const green5 = Color(0xFF234913);
  static const green6 = Color(0xFF2C5819);
  static const green7 = Color(0xFF35691F);
  static const green8 = Color(0xFF3E7C22);
  static const green9 = Color(0xFF58CC02);
  static const green10 = Color(0xFF59BE24);
  static const green11 = Color(0xFF63D721);
  static const green12 = Color(0xFFBAF3A6);
  static const greenA1 = Color(0x0300BB00);
  static const greenA2 = Color(0x0B40F912);
  static const greenA3 = Color(0x1D58FF1A);
  static const greenA4 = Color(0x2D50FF00);
  static const greenA5 = Color(0x3C5EFF1A);
  static const greenA6 = Color(0x4D6BFD2C);
  static const greenA7 = Color(0x5F72FD37);
  static const greenA8 = Color(0x7375FF37);
  static const greenA9 = Color(0xC96BFE00);
  static const greenA10 = Color(0xBA73FE2B);
  static const greenA11 = Color(0xD573FE24);
  static const greenA12 = Color(0xF3C2FEAD);
  static const orange1 = Color(0xFF17120E);
  static const orange2 = Color(0xFF1E160F);
  static const orange3 = Color(0xFF331E0B);
  static const orange4 = Color(0xFF462100);
  static const orange5 = Color(0xFF562800);
  static const orange6 = Color(0xFF66350C);
  static const orange7 = Color(0xFF7E451D);
  static const orange8 = Color(0xFFA35829);
  static const orange9 = Color(0xFFF76B15);
  static const orange10 = Color(0xFFFF801F);
  static const orange11 = Color(0xFFFFA057);
  static const orange12 = Color(0xFFFFE0C2);
  static const orangeA1 = Color(0x07EC3600);
  static const orangeA2 = Color(0x0EFE6D00);
  static const orangeA3 = Color(0x25FB6A00);
  static const orangeA4 = Color(0x39FF5900);
  static const orangeA5 = Color(0x4AFF6100);
  static const orangeA6 = Color(0x5CFD7504);
  static const orangeA7 = Color(0x75FF832C);
  static const orangeA8 = Color(0x9DFE8438);
  static const orangeA9 = Color(0xF7FE6D15);
  static const orangeA10 = Color(0xFFFF801F);
  static const orangeA11 = Color(0xFFFFA057);
  static const orangeA12 = Color(0xFFFFE0C2);
  static const amber1 = Color(0xFF16120C);
  static const amber2 = Color(0xFF1D180F);
  static const amber3 = Color(0xFF302008);
  static const amber4 = Color(0xFF3F2700);
  static const amber5 = Color(0xFF4D3000);
  static const amber6 = Color(0xFF5C3D05);
  static const amber7 = Color(0xFF714F19);
  static const amber8 = Color(0xFF8F6424);
  static const amber9 = Color(0xFFFFC53D);
  static const amber10 = Color(0xFFFFD60A);
  static const amber11 = Color(0xFFFFCA16);
  static const amber12 = Color(0xFFFFE7B3);
  static const amberA1 = Color(0x06E63C00);
  static const amberA2 = Color(0x0DFD9B00);
  static const amberA3 = Color(0x22FA8200);
  static const amberA4 = Color(0x32FC8200);
  static const amberA5 = Color(0x41FD8B00);
  static const amberA6 = Color(0x51FD9B00);
  static const amberA7 = Color(0x67FFAB25);
  static const amberA8 = Color(0x87FFAE35);
  static const amberA9 = Color(0xFFFFC53D);
  static const amberA10 = Color(0xFFFFD60A);
  static const amberA11 = Color(0xFFFFCA16);
  static const amberA12 = Color(0xFFFFE7B3);
  static const mint1 = Color(0xFF0E1515);
  static const mint2 = Color(0xFF0F1B1B);
  static const mint3 = Color(0xFF092C2B);
  static const mint4 = Color(0xFF003A38);
  static const mint5 = Color(0xFF004744);
  static const mint6 = Color(0xFF105650);
  static const mint7 = Color(0xFF1E685F);
  static const mint8 = Color(0xFF277F70);
  static const mint9 = Color(0xFF86EAD4);
  static const mint10 = Color(0xFFA8F5E5);
  static const mint11 = Color(0xFF58D5BA);
  static const mint12 = Color(0xFFC4F5E1);
  static const mintA1 = Color(0x0500DEDE);
  static const mintA2 = Color(0x0B00F9F9);
  static const mintA3 = Color(0x1D00FFF6);
  static const mintA4 = Color(0x2C00FFF4);
  static const mintA5 = Color(0x3A00FFF2);
  static const mintA6 = Color(0x4A0EFFEB);
  static const mintA7 = Color(0x5E34FDE5);
  static const mintA8 = Color(0x7641FFDF);
  static const mintA9 = Color(0xE992FFE7);
  static const mintA10 = Color(0xF5AEFEED);
  static const mintA11 = Color(0xD267FFDE);
  static const mintA12 = Color(0xF5CBFEE9);
}

abstract final class AppRadixColors {
  static const brandSeed = Color(0xFF1CB0F6);
  static const lightBackground = Color(0xFFFFFFFF);
  static const darkBackground = Color(0xFF111111);

  static RadixThemePalette forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static const light = RadixThemePalette(
    gray: RadixScale._([
      AppRadixLight.gray1,
      AppRadixLight.gray2,
      AppRadixLight.gray3,
      AppRadixLight.gray4,
      AppRadixLight.gray5,
      AppRadixLight.gray6,
      AppRadixLight.gray7,
      AppRadixLight.gray8,
      AppRadixLight.gray9,
      AppRadixLight.gray10,
      AppRadixLight.gray11,
      AppRadixLight.gray12,
    ]),
    grayAlpha: RadixScale._([
      AppRadixLight.grayA1,
      AppRadixLight.grayA2,
      AppRadixLight.grayA3,
      AppRadixLight.grayA4,
      AppRadixLight.grayA5,
      AppRadixLight.grayA6,
      AppRadixLight.grayA7,
      AppRadixLight.grayA8,
      AppRadixLight.grayA9,
      AppRadixLight.grayA10,
      AppRadixLight.grayA11,
      AppRadixLight.grayA12,
    ]),
    red: RadixScale._([
      AppRadixLight.red1,
      AppRadixLight.red2,
      AppRadixLight.red3,
      AppRadixLight.red4,
      AppRadixLight.red5,
      AppRadixLight.red6,
      AppRadixLight.red7,
      AppRadixLight.red8,
      AppRadixLight.red9,
      AppRadixLight.red10,
      AppRadixLight.red11,
      AppRadixLight.red12,
    ]),
    redAlpha: RadixScale._([
      AppRadixLight.redA1,
      AppRadixLight.redA2,
      AppRadixLight.redA3,
      AppRadixLight.redA4,
      AppRadixLight.redA5,
      AppRadixLight.redA6,
      AppRadixLight.redA7,
      AppRadixLight.redA8,
      AppRadixLight.redA9,
      AppRadixLight.redA10,
      AppRadixLight.redA11,
      AppRadixLight.redA12,
    ]),
    purple: RadixScale._([
      AppRadixLight.purple1,
      AppRadixLight.purple2,
      AppRadixLight.purple3,
      AppRadixLight.purple4,
      AppRadixLight.purple5,
      AppRadixLight.purple6,
      AppRadixLight.purple7,
      AppRadixLight.purple8,
      AppRadixLight.purple9,
      AppRadixLight.purple10,
      AppRadixLight.purple11,
      AppRadixLight.purple12,
    ]),
    purpleAlpha: RadixScale._([
      AppRadixLight.purpleA1,
      AppRadixLight.purpleA2,
      AppRadixLight.purpleA3,
      AppRadixLight.purpleA4,
      AppRadixLight.purpleA5,
      AppRadixLight.purpleA6,
      AppRadixLight.purpleA7,
      AppRadixLight.purpleA8,
      AppRadixLight.purpleA9,
      AppRadixLight.purpleA10,
      AppRadixLight.purpleA11,
      AppRadixLight.purpleA12,
    ]),
    blue: RadixScale._([
      AppRadixLight.blue1,
      AppRadixLight.blue2,
      AppRadixLight.blue3,
      AppRadixLight.blue4,
      AppRadixLight.blue5,
      AppRadixLight.blue6,
      AppRadixLight.blue7,
      AppRadixLight.blue8,
      AppRadixLight.blue9,
      AppRadixLight.blue10,
      AppRadixLight.blue11,
      AppRadixLight.blue12,
    ]),
    blueAlpha: RadixScale._([
      AppRadixLight.blueA1,
      AppRadixLight.blueA2,
      AppRadixLight.blueA3,
      AppRadixLight.blueA4,
      AppRadixLight.blueA5,
      AppRadixLight.blueA6,
      AppRadixLight.blueA7,
      AppRadixLight.blueA8,
      AppRadixLight.blueA9,
      AppRadixLight.blueA10,
      AppRadixLight.blueA11,
      AppRadixLight.blueA12,
    ]),
    green: RadixScale._([
      AppRadixLight.green1,
      AppRadixLight.green2,
      AppRadixLight.green3,
      AppRadixLight.green4,
      AppRadixLight.green5,
      AppRadixLight.green6,
      AppRadixLight.green7,
      AppRadixLight.green8,
      AppRadixLight.green9,
      AppRadixLight.green10,
      AppRadixLight.green11,
      AppRadixLight.green12,
    ]),
    greenAlpha: RadixScale._([
      AppRadixLight.greenA1,
      AppRadixLight.greenA2,
      AppRadixLight.greenA3,
      AppRadixLight.greenA4,
      AppRadixLight.greenA5,
      AppRadixLight.greenA6,
      AppRadixLight.greenA7,
      AppRadixLight.greenA8,
      AppRadixLight.greenA9,
      AppRadixLight.greenA10,
      AppRadixLight.greenA11,
      AppRadixLight.greenA12,
    ]),
    orange: RadixScale._([
      AppRadixLight.orange1,
      AppRadixLight.orange2,
      AppRadixLight.orange3,
      AppRadixLight.orange4,
      AppRadixLight.orange5,
      AppRadixLight.orange6,
      AppRadixLight.orange7,
      AppRadixLight.orange8,
      AppRadixLight.orange9,
      AppRadixLight.orange10,
      AppRadixLight.orange11,
      AppRadixLight.orange12,
    ]),
    orangeAlpha: RadixScale._([
      AppRadixLight.orangeA1,
      AppRadixLight.orangeA2,
      AppRadixLight.orangeA3,
      AppRadixLight.orangeA4,
      AppRadixLight.orangeA5,
      AppRadixLight.orangeA6,
      AppRadixLight.orangeA7,
      AppRadixLight.orangeA8,
      AppRadixLight.orangeA9,
      AppRadixLight.orangeA10,
      AppRadixLight.orangeA11,
      AppRadixLight.orangeA12,
    ]),
    amber: RadixScale._([
      AppRadixLight.amber1,
      AppRadixLight.amber2,
      AppRadixLight.amber3,
      AppRadixLight.amber4,
      AppRadixLight.amber5,
      AppRadixLight.amber6,
      AppRadixLight.amber7,
      AppRadixLight.amber8,
      AppRadixLight.amber9,
      AppRadixLight.amber10,
      AppRadixLight.amber11,
      AppRadixLight.amber12,
    ]),
    amberAlpha: RadixScale._([
      AppRadixLight.amberA1,
      AppRadixLight.amberA2,
      AppRadixLight.amberA3,
      AppRadixLight.amberA4,
      AppRadixLight.amberA5,
      AppRadixLight.amberA6,
      AppRadixLight.amberA7,
      AppRadixLight.amberA8,
      AppRadixLight.amberA9,
      AppRadixLight.amberA10,
      AppRadixLight.amberA11,
      AppRadixLight.amberA12,
    ]),
    mint: RadixScale._([
      AppRadixLight.mint1,
      AppRadixLight.mint2,
      AppRadixLight.mint3,
      AppRadixLight.mint4,
      AppRadixLight.mint5,
      AppRadixLight.mint6,
      AppRadixLight.mint7,
      AppRadixLight.mint8,
      AppRadixLight.mint9,
      AppRadixLight.mint10,
      AppRadixLight.mint11,
      AppRadixLight.mint12,
    ]),
    mintAlpha: RadixScale._([
      AppRadixLight.mintA1,
      AppRadixLight.mintA2,
      AppRadixLight.mintA3,
      AppRadixLight.mintA4,
      AppRadixLight.mintA5,
      AppRadixLight.mintA6,
      AppRadixLight.mintA7,
      AppRadixLight.mintA8,
      AppRadixLight.mintA9,
      AppRadixLight.mintA10,
      AppRadixLight.mintA11,
      AppRadixLight.mintA12,
    ]),
  );

  static const dark = RadixThemePalette(
    gray: RadixScale._([
      AppRadixDark.gray1,
      AppRadixDark.gray2,
      AppRadixDark.gray3,
      AppRadixDark.gray4,
      AppRadixDark.gray5,
      AppRadixDark.gray6,
      AppRadixDark.gray7,
      AppRadixDark.gray8,
      AppRadixDark.gray9,
      AppRadixDark.gray10,
      AppRadixDark.gray11,
      AppRadixDark.gray12,
    ]),
    grayAlpha: RadixScale._([
      AppRadixDark.grayA1,
      AppRadixDark.grayA2,
      AppRadixDark.grayA3,
      AppRadixDark.grayA4,
      AppRadixDark.grayA5,
      AppRadixDark.grayA6,
      AppRadixDark.grayA7,
      AppRadixDark.grayA8,
      AppRadixDark.grayA9,
      AppRadixDark.grayA10,
      AppRadixDark.grayA11,
      AppRadixDark.grayA12,
    ]),
    red: RadixScale._([
      AppRadixDark.red1,
      AppRadixDark.red2,
      AppRadixDark.red3,
      AppRadixDark.red4,
      AppRadixDark.red5,
      AppRadixDark.red6,
      AppRadixDark.red7,
      AppRadixDark.red8,
      AppRadixDark.red9,
      AppRadixDark.red10,
      AppRadixDark.red11,
      AppRadixDark.red12,
    ]),
    redAlpha: RadixScale._([
      AppRadixDark.redA1,
      AppRadixDark.redA2,
      AppRadixDark.redA3,
      AppRadixDark.redA4,
      AppRadixDark.redA5,
      AppRadixDark.redA6,
      AppRadixDark.redA7,
      AppRadixDark.redA8,
      AppRadixDark.redA9,
      AppRadixDark.redA10,
      AppRadixDark.redA11,
      AppRadixDark.redA12,
    ]),
    purple: RadixScale._([
      AppRadixDark.purple1,
      AppRadixDark.purple2,
      AppRadixDark.purple3,
      AppRadixDark.purple4,
      AppRadixDark.purple5,
      AppRadixDark.purple6,
      AppRadixDark.purple7,
      AppRadixDark.purple8,
      AppRadixDark.purple9,
      AppRadixDark.purple10,
      AppRadixDark.purple11,
      AppRadixDark.purple12,
    ]),
    purpleAlpha: RadixScale._([
      AppRadixDark.purpleA1,
      AppRadixDark.purpleA2,
      AppRadixDark.purpleA3,
      AppRadixDark.purpleA4,
      AppRadixDark.purpleA5,
      AppRadixDark.purpleA6,
      AppRadixDark.purpleA7,
      AppRadixDark.purpleA8,
      AppRadixDark.purpleA9,
      AppRadixDark.purpleA10,
      AppRadixDark.purpleA11,
      AppRadixDark.purpleA12,
    ]),
    blue: RadixScale._([
      AppRadixDark.blue1,
      AppRadixDark.blue2,
      AppRadixDark.blue3,
      AppRadixDark.blue4,
      AppRadixDark.blue5,
      AppRadixDark.blue6,
      AppRadixDark.blue7,
      AppRadixDark.blue8,
      AppRadixDark.blue9,
      AppRadixDark.blue10,
      AppRadixDark.blue11,
      AppRadixDark.blue12,
    ]),
    blueAlpha: RadixScale._([
      AppRadixDark.blueA1,
      AppRadixDark.blueA2,
      AppRadixDark.blueA3,
      AppRadixDark.blueA4,
      AppRadixDark.blueA5,
      AppRadixDark.blueA6,
      AppRadixDark.blueA7,
      AppRadixDark.blueA8,
      AppRadixDark.blueA9,
      AppRadixDark.blueA10,
      AppRadixDark.blueA11,
      AppRadixDark.blueA12,
    ]),
    green: RadixScale._([
      AppRadixDark.green1,
      AppRadixDark.green2,
      AppRadixDark.green3,
      AppRadixDark.green4,
      AppRadixDark.green5,
      AppRadixDark.green6,
      AppRadixDark.green7,
      AppRadixDark.green8,
      AppRadixDark.green9,
      AppRadixDark.green10,
      AppRadixDark.green11,
      AppRadixDark.green12,
    ]),
    greenAlpha: RadixScale._([
      AppRadixDark.greenA1,
      AppRadixDark.greenA2,
      AppRadixDark.greenA3,
      AppRadixDark.greenA4,
      AppRadixDark.greenA5,
      AppRadixDark.greenA6,
      AppRadixDark.greenA7,
      AppRadixDark.greenA8,
      AppRadixDark.greenA9,
      AppRadixDark.greenA10,
      AppRadixDark.greenA11,
      AppRadixDark.greenA12,
    ]),
    orange: RadixScale._([
      AppRadixDark.orange1,
      AppRadixDark.orange2,
      AppRadixDark.orange3,
      AppRadixDark.orange4,
      AppRadixDark.orange5,
      AppRadixDark.orange6,
      AppRadixDark.orange7,
      AppRadixDark.orange8,
      AppRadixDark.orange9,
      AppRadixDark.orange10,
      AppRadixDark.orange11,
      AppRadixDark.orange12,
    ]),
    orangeAlpha: RadixScale._([
      AppRadixDark.orangeA1,
      AppRadixDark.orangeA2,
      AppRadixDark.orangeA3,
      AppRadixDark.orangeA4,
      AppRadixDark.orangeA5,
      AppRadixDark.orangeA6,
      AppRadixDark.orangeA7,
      AppRadixDark.orangeA8,
      AppRadixDark.orangeA9,
      AppRadixDark.orangeA10,
      AppRadixDark.orangeA11,
      AppRadixDark.orangeA12,
    ]),
    amber: RadixScale._([
      AppRadixDark.amber1,
      AppRadixDark.amber2,
      AppRadixDark.amber3,
      AppRadixDark.amber4,
      AppRadixDark.amber5,
      AppRadixDark.amber6,
      AppRadixDark.amber7,
      AppRadixDark.amber8,
      AppRadixDark.amber9,
      AppRadixDark.amber10,
      AppRadixDark.amber11,
      AppRadixDark.amber12,
    ]),
    amberAlpha: RadixScale._([
      AppRadixDark.amberA1,
      AppRadixDark.amberA2,
      AppRadixDark.amberA3,
      AppRadixDark.amberA4,
      AppRadixDark.amberA5,
      AppRadixDark.amberA6,
      AppRadixDark.amberA7,
      AppRadixDark.amberA8,
      AppRadixDark.amberA9,
      AppRadixDark.amberA10,
      AppRadixDark.amberA11,
      AppRadixDark.amberA12,
    ]),
    mint: RadixScale._([
      AppRadixDark.mint1,
      AppRadixDark.mint2,
      AppRadixDark.mint3,
      AppRadixDark.mint4,
      AppRadixDark.mint5,
      AppRadixDark.mint6,
      AppRadixDark.mint7,
      AppRadixDark.mint8,
      AppRadixDark.mint9,
      AppRadixDark.mint10,
      AppRadixDark.mint11,
      AppRadixDark.mint12,
    ]),
    mintAlpha: RadixScale._([
      AppRadixDark.mintA1,
      AppRadixDark.mintA2,
      AppRadixDark.mintA3,
      AppRadixDark.mintA4,
      AppRadixDark.mintA5,
      AppRadixDark.mintA6,
      AppRadixDark.mintA7,
      AppRadixDark.mintA8,
      AppRadixDark.mintA9,
      AppRadixDark.mintA10,
      AppRadixDark.mintA11,
      AppRadixDark.mintA12,
    ]),
  );
}
