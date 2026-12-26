import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'config.dart';
import 'pix.dart';

void main() => runApp(const WispStickerApp());

const bg = Color(0xFF070B1F);
const card = Color(0xFF171E42);
const card2 = Color(0xFF1E2757);
const blue = Color(0xFF2D9CDB);
const purple = Color(0xFF9B51E0);
const pink = Color(0xFFD65DB1);
const gold = Color(0xFFFFC94D);

/// Fundo profissional azul/roxo com brilhos suaves, igual em todas
/// as telas do app.
class WispBackground extends StatelessWidget {
  final Widget child;
  const WispBackground({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0A1233), Color(0xFF120B2E), Color(0xFF070B1F)],
        ),
      ),
      child: Stack(children: [
        Positioned(
          top: -90,
          right: -70,
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                purple.withValues(alpha: 0.34),
                purple.withValues(alpha: 0),
              ]),
            ),
          ),
        ),
        Positioned(
          bottom: -110,
          left: -80,
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                blue.withValues(alpha: 0.26),
                blue.withValues(alpha: 0),
              ]),
            ),
          ),
        ),
        child,
      ]),
    );
  }
}

/// Cartao com gradiente, borda fina e sombra.
BoxDecoration wispCard({double radius = 22, bool premium = false}) {
  return BoxDecoration(
    gradient: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [card2, card],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
        color: premium
            ? gold.withValues(alpha: 0.55)
            : Colors.white.withValues(alpha: 0.08)),
    boxShadow: [
      BoxShadow(
          color: Colors.black.withValues(alpha: 0.35),
          blurRadius: 18,
          offset: const Offset(0, 8)),
      if (premium)
        BoxShadow(
            color: gold.withValues(alpha: 0.16),
            blurRadius: 22,
            offset: const Offset(0, 6)),
    ],
  );
}

Widget premiumBadge({String? label}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFFFFD76A), gold]),
      borderRadius: BorderRadius.circular(999),
      boxShadow: [
        BoxShadow(
            color: gold.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 3)),
      ],
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.workspace_premium, size: 14, color: Color(0xFF4A2E00)),
      const SizedBox(width: 4),
      Text(label ?? 'PREMIUM',
          style: const TextStyle(
              color: Color(0xFF4A2E00),
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6)),
    ]),
  );
}

Widget sectionTitle(String title, {String? sub, IconData? icon}) {
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [
      if (icon != null) ...[
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [blue, purple]),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: Colors.white, size: 17),
        ),
        const SizedBox(width: 10),
      ],
      Expanded(
        child: Text(title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
      ),
    ]),
    if (sub != null) ...[
      const SizedBox(height: 6),
      Text(sub, style: const TextStyle(color: Colors.white60, height: 1.35)),
    ],
  ]);
}

/// Entrada suave dos cards.
class RiseIn extends StatelessWidget {
  final int index;
  final Widget child;
  const RiseIn({super.key, required this.index, required this.child});
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + (index % 8) * 45),
      curve: Curves.easeOutCubic,
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: c),
      ),
      child: child,
    );
  }
}
const _channel = MethodChannel('wispsticker/whatsapp');

String _norm(String s) {
  var out = s.trim().toLowerCase();
  const map = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'é': 'e', 'ê': 'e',
    'í': 'i', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ú': 'u', 'ç': 'c',
  };
  map.forEach((k, v) => out = out.replaceAll(k, v));
  return out;
}

/// Animada sem conversor pesado: gif da galeria e figurinha animada
/// compartilhada em WebP (detectada em _isAnimatedWebp). Video da
/// galeria nao vira figurinha dentro do app, pra ele ficar leve.
bool _isAnimatedSource(String path) => path.toLowerCase().endsWith('.gif');

const videoWarning =
    'Video da galeria nao vira figurinha dentro do app, pra ele ficar leve. '
    'Usa um gif, ou compartilha uma figurinha animada pronta do WhatsApp pro WispSticker.';

/// Som da figurinha sem conversor: so audio .opus/.ogg ja pronto
/// (o formato dos audios do WhatsApp) entra como esta.
bool _isOpusAudio(String path) {
  final p = path.toLowerCase();
  return p.endsWith('.opus') || p.endsWith('.ogg');
}

bool _isVideoSource(String path) {
  final p = path.toLowerCase();
  return p.endsWith('.mp4') || p.endsWith('.mov') || p.endsWith('.webm') ||
      p.endsWith('.mkv') || p.endsWith('.avi') || p.endsWith('.3gp');
}

/// Figurinha animada compartilhada costuma vir em WebP animado:
/// o cabecalho VP8X marca animacao e o trecho ANIM aparece no comeco.
Future<bool> _isAnimatedWebp(String path) async {
  if (!path.toLowerCase().endsWith('.webp')) return false;
  try {
    final raf = await File(path).open();
    final head = await raf.read(1024);
    await raf.close();
    final text = String.fromCharCodes(head);
    return text.contains('ANIM') ||
        (head.length > 20 &&
            text.substring(12, 16) == 'VP8X' &&
            (head[20] & 0x02) != 0);
  } catch (_) {
    return false;
  }
}

/// Midias recebidas pelo compartilhar do Android (ex.: segurar nas
/// figurinhas no WhatsApp e compartilhar pro WispSticker).
class SharedMediaBatch {
  final int id;
  final List<String> paths;
  final int total;
  final int failed; // quantas nao deu pra ler (as outras carregam)
  final String diag; // diagnostico do compartilhar (painel do dono)
  const SharedMediaBatch(
      this.id, this.paths, this.total, this.failed, this.diag);
}

class SharedInbox {
  static final ValueNotifier<SharedMediaBatch?> pending =
      ValueNotifier<SharedMediaBatch?>(null);
  static bool _started = false;
  static int _lastId = 0;
  static String lastDiag = '';

  static void _receive(dynamic raw) {
    if (raw is! Map) return;
    final id = (raw['id'] as num?)?.toInt() ?? 0;
    if (id != 0 && id == _lastId) return;
    if (id != 0) _lastId = id;
    final paths = ((raw['paths'] as List?) ?? [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .take(15)
        .toList();
    final total = (raw['total'] as num?)?.toInt() ?? paths.length;
    final failed = (raw['failed'] as num?)?.toInt() ?? 0;
    final diag = (raw['diag'] ?? '').toString();
    if (diag.isNotEmpty) lastDiag = diag;
    pending.value = SharedMediaBatch(id, paths, total, failed, diag);
  }

  static Future<void> start() async {
    if (_started) return;
    _started = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'sharedMedia') _receive(call.arguments);
      return null;
    });
    try {
      await _channel.invokeMethod('sharedReady');
    } catch (_) {}
    await refresh();
  }

  static Future<void> refresh() async {
    try {
      _receive(await _channel.invokeMethod('getSharedMedia'));
    } catch (_) {
      // Sem compartilhar pendente: segue o uso normal do app.
    }
  }
}

/// Pacote guardado no aparelho. As figurinhas ja ficam prontas nos
/// arquivos internos: PNG 512 (parada) ou WebP animado 512 (gif/WebP),
/// sem borda branca. Som opcional por figurinha em .opus.
class StickerPack {
  final String id;
  final String name;
  final String category;
  final String author;
  final List<String> files;
  final List<String> sounds; // paralelo a files, '' = sem som
  final bool animated;
  final bool premium;
  final double price; // 0 = preco geral das figurinhas premium
  final String whatsappName; // descricao/nome no WhatsApp (so o dono edita)
  final String whatsappPublisher; // autor/editora no WhatsApp (so o dono)
  StickerPack({
    required this.id,
    required this.name,
    required this.category,
    required this.author,
    required this.files,
    required this.sounds,
    required this.animated,
    this.premium = false,
    this.price = 0,
    this.whatsappName = '',
    this.whatsappPublisher = '',
  });
  String get waName =>
      whatsappName.trim().isEmpty ? 'WispSticker - $name' : whatsappName.trim();
  String get waPublisher =>
      whatsappPublisher.trim().isEmpty ? author : whatsappPublisher.trim();
  int get count => files.length;
  bool get hasSound => sounds.any((s) => s.isNotEmpty);
}

/// Rascunho de figurinha no editor.
class Draft {
  String source;
  bool animated;
  String shape; // quadrado, inteira, circulo, coracao, estrela, arredondado
  double zoom;
  double offX; // -1..1
  double offY;
  double start; // segundos (gif/WebP animado)
  double seconds; // duracao escolhida, maximo 10
  String? audioPath; // audio .opus escolhido pra essa figurinha
  Draft(this.source)
      : animated = _isAnimatedSource(source),
        shape = 'quadrado',
        zoom = 1,
        offX = 0,
        offY = 0,
        start = 0,
        seconds = 5;
}

const shapes = <String, String>{
  'quadrado': 'Quadrado',
  'inteira': 'Inteira',
  'circulo': 'Circulo',
  'coracao': 'Coracao',
  'estrela': 'Estrela',
  'arredondado': 'Arredondado',
};

Path shapePath(String shape, Size size) {
  final w = size.width, h = size.height;
  final p = Path();
  switch (shape) {
    case 'circulo':
      p.addOval(Rect.fromLTWH(0, 0, w, h));
      break;
    case 'arredondado':
      p.addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, w, h), Radius.circular(w * 0.18)));
      break;
    case 'coracao':
      p.moveTo(w * 0.5, h * 0.92);
      p.cubicTo(w * 0.05, h * 0.62, w * 0.02, h * 0.30, w * 0.20, h * 0.14);
      p.cubicTo(w * 0.34, h * 0.02, w * 0.48, h * 0.10, w * 0.5, h * 0.24);
      p.cubicTo(w * 0.52, h * 0.10, w * 0.66, h * 0.02, w * 0.80, h * 0.14);
      p.cubicTo(w * 0.98, h * 0.30, w * 0.95, h * 0.62, w * 0.5, h * 0.92);
      p.close();
      break;
    case 'estrela':
      for (int i = 0; i < 10; i++) {
        final r = i.isEven ? w * 0.5 : w * 0.21;
        final a = -math.pi / 2 + i * math.pi / 5;
        final x = w / 2 + r * math.cos(a);
        final y = h / 2 + r * math.sin(a);
        if (i == 0) {
          p.moveTo(x, y);
        } else {
          p.lineTo(x, y);
        }
      }
      p.close();
      break;
    default: // quadrado e inteira: a tela toda
      p.addRect(Rect.fromLTWH(0, 0, w, h));
  }
  return p;
}

class WispStickerApp extends StatelessWidget {
  const WispStickerApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WispSticker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
            primary: blue, secondary: purple, surface: card),
        appBarTheme: const AppBarTheme(
            backgroundColor: Colors.transparent,
            elevation: 0,
            centerTitle: false,
            titleTextStyle: TextStyle(
                color: Colors.white,
                fontSize: 21,
                fontWeight: FontWeight.w900)),
        chipTheme: ChipThemeData(
          backgroundColor: card,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999)),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: card2,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      home: const Gate(),
    );
  }
}

/// Conta local no aparelho: e-mail + senha so em hash com sal.
class LocalAccount {
  static String _hash(String salt, String password) {
    List<int> bytes = utf8.encode('$salt:$password');
    for (var i = 0; i < 10000; i++) {
      bytes = Uint8List.fromList(sha256.convert(bytes).bytes);
    }
    return base64Encode(bytes);
  }

  static Future<Map<String, dynamic>> _all(SharedPreferences p) async {
    try {
      return Map<String, dynamic>.from(
          jsonDecode(p.getString('localAccounts') ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<bool> exists(String email) async {
    final p = await SharedPreferences.getInstance();
    return (await _all(p)).containsKey(email);
  }

  static Future<void> create(String email, String password) async {
    final p = await SharedPreferences.getInstance();
    final all = await _all(p);
    final rnd = math.Random.secure();
    final salt =
        base64Encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
    all[email] = {
      'salt': salt,
      'hash': _hash(salt, password),
      'createdAt': DateTime.now().millisecondsSinceEpoch
    };
    await p.setString('localAccounts', jsonEncode(all));
  }

  static Future<bool> check(String email, String password) async {
    final p = await SharedPreferences.getInstance();
    final rec = (await _all(p))[email];
    if (rec is! Map) return false;
    return rec['hash'] == _hash(rec['salt'].toString(), password);
  }

  static Future<void> startSession(String email) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('localEmail', email);
    await p.setBool('isOwner', email == WispConfig.ownerEmail);
  }

  static Future<String> currentEmail() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('localEmail') ?? '';
  }
}


/// Premium sem anuncios, sem servidor: a pessoa paga o Pix, o dono
/// gera o codigo de liberacao no painel dele com o e-mail dela, e ela
/// cola o codigo nas configuracoes. Quem e premium nao ve anuncio.
class Premium {
  static String codeFor(String email) {
    final h = sha256
        .convert(utf8.encode('wispsticker-premium:${email.trim().toLowerCase()}'))
        .toString()
        .toUpperCase();
    return 'WISP-${h.substring(0, 4)}-${h.substring(4, 8)}';
  }

  static Future<bool> isPremium(String email) async {
    if (email == WispConfig.ownerEmail) return true;
    final p = await SharedPreferences.getInstance();
    return p.getBool('premium:$email') ?? false;
  }

  static Future<bool> redeem(String email, String code) async {
    if (code.trim().toUpperCase() != codeFor(email)) return false;
    final p = await SharedPreferences.getInstance();
    await p.setBool('premium:$email', true);
    return true;
  }

  static Future<double> price() async {
    final p = await SharedPreferences.getInstance();
    return p.getDouble('premiumPrice') ?? WispConfig.premiumPrice;
  }

  static Future<void> setPrice(double v) async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble('premiumPrice', v);
  }

  /// Preco geral dos pacotes premium (o dono escolhe no painel).
  static Future<double> packPrice() async {
    final p = await SharedPreferences.getInstance();
    return p.getDouble('premiumPackPrice') ?? WispConfig.premiumPackPrice;
  }

  static Future<void> setPackPrice(double v) async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble('premiumPackPrice', v);
  }

  static String codeForPack(String email, String packId) {
    final h = sha256
        .convert(utf8.encode(
            'wispsticker-pack:$packId:${email.trim().toLowerCase()}'))
        .toString()
        .toUpperCase();
    return 'WISP-${h.substring(0, 4)}-${h.substring(4, 8)}';
  }

  static Future<bool> isPackUnlocked(String email, StickerPack pack) async {
    if (!pack.premium || email == WispConfig.ownerEmail) return true;
    final p = await SharedPreferences.getInstance();
    return p.getBool('pack:$email:${pack.id}') ?? false;
  }

  static Future<bool> redeemPack(
      String email, StickerPack pack, String code) async {
    if (code.trim().toUpperCase() != codeForPack(email, pack.id)) {
      return false;
    }
    final p = await SharedPreferences.getInstance();
    await p.setBool('pack:$email:${pack.id}', true);
    return true;
  }
}

/// Registro local de pedidos/liberacoes (sem servidor: fica neste
/// aparelho; o dono ve no painel o que ele gerou/liberou aqui).
class SalesLog {
  static Future<void> add(String type, String email, String item,
      double price, String status) async {
    final p = await SharedPreferences.getInstance();
    final list = await load();
    list.insert(0, {
      'type': type,
      'email': email,
      'item': item,
      'price': price,
      'status': status,
      'at': DateTime.now().millisecondsSinceEpoch,
    });
    await p.setString('salesLog', jsonEncode(list.take(100).toList()));
  }

  static Future<List<Map<String, dynamic>>> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      return (jsonDecode(p.getString('salesLog') ?? '[]') as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }
}

String money(double v) => 'R\$ ${v.toStringAsFixed(2).replaceAll('.', ',')}';

Future<String> _filesDir() async {
  return await _channel.invokeMethod<String>('filesDir') ?? '';
}

/// Processamento das figurinhas, sem conversor pesado:
/// foto vira PNG 512 recortado na forma escolhida, sem borda branca;
/// gif e WebP animado viram WebP animado 512 (quadros decodificados
/// pelo Flutter, cada quadro comprimido pelo Android e montados num
/// WebP animado aqui mesmo), dentro dos 500KB e 10s do WhatsApp;
/// audio .opus pronto entra como esta. Video da galeria nao entra.
class StickerMaker {
  /// Duracao do gif/WebP animado lendo o proprio arquivo.
  static Future<double?> durationOf(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final p = path.toLowerCase();
      int? ms;
      if (p.endsWith('.gif')) ms = _gifDurationMs(bytes);
      if (p.endsWith('.webp')) ms = _webpDurationMs(bytes);
      return ms == null ? null : ms / 1000.0;
    } catch (_) {
      return null;
    }
  }

  static int? _gifDurationMs(Uint8List d) {
    if (d.length < 13 || d[0] != 0x47 || d[1] != 0x49 || d[2] != 0x46) {
      return null;
    }
    var i = 13;
    final packed = d[10];
    if ((packed & 0x80) != 0) i += 3 * (1 << ((packed & 7) + 1));
    var total = 0;
    int subBlocks(int j) {
      while (j < d.length) {
        final n = d[j];
        j++;
        if (n == 0) break;
        j += n;
      }
      return j;
    }

    while (i < d.length) {
      final b = d[i];
      i++;
      if (b == 0x3B) break;
      if (b == 0x21) {
        if (i >= d.length) break;
        final label = d[i];
        i++;
        if (label == 0xF9 && i < d.length && d[i] >= 3 && i + 4 <= d.length) {
          final delay = (d[i + 2] | (d[i + 3] << 8)) * 10;
          total += delay > 0 ? delay : 100;
        }
        i = subBlocks(i);
      } else if (b == 0x2C) {
        if (i + 9 > d.length) break;
        final p = d[i + 8];
        i += 9;
        if ((p & 0x80) != 0) i += 3 * (1 << ((p & 7) + 1));
        i++; // tamanho minimo do LZW
        i = subBlocks(i);
      } else {
        break;
      }
    }
    return total > 0 ? total : null;
  }

  static int? _webpDurationMs(Uint8List d) {
    var total = 0;
    var found = false;
    var i = 12;
    while (i + 8 <= d.length) {
      final tag = String.fromCharCodes(d.sublist(i, i + 4));
      final size = d[i + 4] | (d[i + 5] << 8) | (d[i + 6] << 16) | (d[i + 7] << 24);
      if (tag == 'ANMF' && i + 8 + 16 <= d.length) {
        final o = i + 8;
        total += d[o + 12] | (d[o + 13] << 8) | (d[o + 14] << 16);
        found = true;
      }
      i += 8 + size + (size % 2);
    }
    return found ? total : null;
  }

  /// Tamanho do canvas de um WebP (VP8X, VP8 ou VP8L), se der pra ler.
  static List<int>? _webpCanvas(Uint8List d) {
    var i = 12;
    while (i + 8 <= d.length) {
      final tag = String.fromCharCodes(d.sublist(i, i + 4));
      final size = d[i + 4] | (d[i + 5] << 8) | (d[i + 6] << 16) | (d[i + 7] << 24);
      final o = i + 8;
      if (tag == 'VP8X' && o + 10 <= d.length) {
        return [
          1 + (d[o + 4] | (d[o + 5] << 8) | (d[o + 6] << 16)),
          1 + (d[o + 7] | (d[o + 8] << 8) | (d[o + 9] << 16)),
        ];
      }
      if (tag == 'VP8 ' && o + 10 <= d.length) {
        return [
          (d[o + 6] | (d[o + 7] << 8)) & 0x3FFF,
          (d[o + 8] | (d[o + 9] << 8)) & 0x3FFF,
        ];
      }
      if (tag == 'VP8L' && o + 5 <= d.length) {
        final bits = d[o + 1] | (d[o + 2] << 8) | (d[o + 3] << 16) | (d[o + 4] << 24);
        return [1 + (bits & 0x3FFF), 1 + ((bits >> 14) & 0x3FFF)];
      }
      i += 8 + size + (size % 2);
    }
    return null;
  }

  /// Um quadro recortado na forma/zoom/posicao do editor, PNG 512,
  /// sem borda branca (fora da forma fica transparente).
  static Future<Uint8List> _renderPng(Draft d, ui.Image img) async {
    const size = 512.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.clipPath(shapePath(d.shape, const Size(size, size)));
    double w, h;
    if (d.shape == 'inteira') {
      final sc = math.min(size / img.width, size / img.height) * d.zoom;
      w = img.width * sc;
      h = img.height * sc;
    } else {
      final sc = math.max(size / img.width, size / img.height) * d.zoom;
      w = img.width * sc;
      h = img.height * sc;
    }
    final left = (size - w) / 2 + d.offX * (w - size).abs() / 2;
    final top = (size - h) / 2 + d.offY * (h - size).abs() / 2;
    canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(left, top, w, h),
        Paint()..filterQuality = FilterQuality.high);
    final out = await recorder.endRecording().toImage(512, 512);
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    return data!.buffer.asUint8List();
  }

  static Future<void> makeStatic(Draft d, String outPng) async {
    final raw = await File(d.source).readAsBytes();
    final codec = await ui.instantiateImageCodec(Uint8List.fromList(raw));
    final img = (await codec.getNextFrame()).image;
    final png = await _renderPng(d, img);
    img.dispose();
    codec.dispose();
    await File(outPng).writeAsBytes(png);
  }

  static void _u24(BytesBuilder b, int v) {
    b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF]);
  }

  static void _chunk(BytesBuilder b, String tag, List<int> data) {
    b.add(tag.codeUnits);
    b.add([
      data.length & 0xFF,
      (data.length >> 8) & 0xFF,
      (data.length >> 16) & 0xFF,
      (data.length >> 24) & 0xFF,
    ]);
    b.add(data);
    if (data.length % 2 == 1) b.addByte(0);
  }

  /// Do WebP de um quadro, so os pedacos que vao dentro do ANMF
  /// (ALPH se tiver transparencia, VP8/VP8L). Devolve tambem se
  /// tinha alfa.
  static (Uint8List, bool) _frameBitstream(Uint8List d) {
    final out = BytesBuilder();
    var alpha = false;
    var i = 12;
    while (i + 8 <= d.length) {
      final tag = String.fromCharCodes(d.sublist(i, i + 4));
      final size = d[i + 4] | (d[i + 5] << 8) | (d[i + 6] << 16) | (d[i + 7] << 24);
      if ((tag == 'ALPH' || tag == 'VP8 ' || tag == 'VP8L') &&
          i + 8 + size <= d.length) {
        _chunk(out, tag, d.sublist(i + 8, i + 8 + size));
        if (tag == 'ALPH') alpha = true;
      }
      i += 8 + size + (size % 2);
    }
    return (out.toBytes(), alpha);
  }

  /// Monta o WebP animado 512x512 a partir dos quadros ja em WebP.
  static Uint8List _muxAnimated(List<Uint8List> frames, List<int> durationsMs) {
    final body = BytesBuilder();
    body.add('WEBP'.codeUnits);
    var hasAlpha = false;
    final bitstreams = <Uint8List>[];
    for (final f in frames) {
      final (bs, alpha) = _frameBitstream(f);
      bitstreams.add(bs);
      hasAlpha = hasAlpha || alpha;
    }
    final vp8x = BytesBuilder();
    vp8x.add([hasAlpha ? 0x12 : 0x02, 0, 0, 0]);
    _u24(vp8x, 511);
    _u24(vp8x, 511);
    _chunk(body, 'VP8X', vp8x.toBytes());
    // Fundo transparente, repete pra sempre.
    _chunk(body, 'ANIM', const [0, 0, 0, 0, 0, 0]);
    for (var i = 0; i < bitstreams.length; i++) {
      final anmf = BytesBuilder();
      _u24(anmf, 0);
      _u24(anmf, 0);
      _u24(anmf, 511);
      _u24(anmf, 511);
      _u24(anmf, durationsMs[i].clamp(20, 10000));
      anmf.addByte(3); // descarta pro fundo e nao mistura: quadro inteiro
      anmf.add(bitstreams[i]);
      _chunk(body, 'ANMF', anmf.toBytes());
    }
    final bodyBytes = body.toBytes();
    final riff = BytesBuilder();
    riff.add('RIFF'.codeUnits);
    riff.add([
      bodyBytes.length & 0xFF,
      (bodyBytes.length >> 8) & 0xFF,
      (bodyBytes.length >> 16) & 0xFF,
      (bodyBytes.length >> 24) & 0xFF,
    ]);
    riff.add(bodyBytes);
    return riff.toBytes();
  }

  static Future<void> makeAnimated(Draft d, String outWebp, String workDir) async {
    if (_isVideoSource(d.source)) {
      throw Exception(videoWarning);
    }
    final raw = await File(d.source).readAsBytes();
    final seconds = d.seconds.clamp(0.5, 10.0);
    // Figurinha animada compartilhada ja pronta (512, sem edicao e
    // cabendo no limite): entra como veio, sem recomprimir.
    if (d.source.toLowerCase().endsWith('.webp') &&
        d.shape == 'quadrado' &&
        d.zoom == 1 &&
        d.offX == 0 &&
        d.offY == 0 &&
        d.start == 0 &&
        raw.length <= 500 * 1024) {
      final canvas = _webpCanvas(raw);
      final totalMs = _webpDurationMs(raw);
      if (canvas != null &&
          canvas[0] == 512 &&
          canvas[1] == 512 &&
          (totalMs == null || totalMs <= seconds * 1000 + 500)) {
        await File(outWebp).writeAsBytes(raw);
        return;
      }
    }
    final codec = await ui.instantiateImageCodec(Uint8List.fromList(raw));
    final frameCount = codec.frameCount;
    // Quadros do trecho escolhido, no maximo ~12 por segundo.
    final pngs = <Uint8List>[];
    final startsMs = <int>[];
    var tMs = 0;
    var nextKeepMs = (d.start * 1000).round();
    final endMs = ((d.start + seconds) * 1000).round();
    for (var i = 0; i < frameCount; i++) {
      final frame = await codec.getNextFrame();
      var durMs = frame.duration.inMilliseconds;
      if (durMs <= 0) durMs = 100;
      final frameStart = tMs;
      tMs += durMs;
      if (frameStart >= endMs) {
        frame.image.dispose();
        break;
      }
      if (frameStart + durMs <= d.start * 1000 || frameStart < nextKeepMs) {
        frame.image.dispose();
        continue;
      }
      pngs.add(await _renderPng(d, frame.image));
      startsMs.add(frameStart);
      frame.image.dispose();
      nextKeepMs = frameStart + 83; // ~12 fps
      if (pngs.length >= 120) break;
    }
    codec.dispose();
    if (pngs.isEmpty) {
      throw Exception('Nao achei quadros nesse gif/figurinha animada.');
    }
    if (pngs.length == 1) {
      // Um quadro so: repete pra continuar animada.
      pngs.add(pngs.first);
      startsMs.add(startsMs.first + 500);
    }
    // Tenta qualidade/quadros ate caber nos 500KB do WhatsApp.
    const attempts = [
      [1, 60],
      [1, 40],
      [2, 40],
      [2, 25],
      [3, 20],
      [4, 15],
    ];
    for (final attempt in attempts) {
      final step = attempt[0];
      final quality = attempt[1];
      final idx = <int>[
        for (var i = 0; i < pngs.length; i += step) i,
      ];
      final frames = <Uint8List>[];
      var ok = true;
      for (final i in idx) {
        final webp = await _channel.invokeMethod<Uint8List>('encodeWebp', {
          'png': pngs[i],
          'quality': quality,
        });
        if (webp == null || webp.isEmpty) {
          ok = false;
          break;
        }
        frames.add(webp);
      }
      if (!ok) continue;
      final durations = <int>[];
      for (var j = 0; j < idx.length; j++) {
        final from = startsMs[idx[j]];
        final to = j + 1 < idx.length ? startsMs[idx[j + 1]] : endMs;
        durations.add(math.max(20, to - from));
      }
      final muxed = _muxAnimated(frames, durations);
      if (muxed.length <= 500 * 1024) {
        await File(outWebp).writeAsBytes(muxed);
        return;
      }
    }
    throw Exception(
        'Esse gif ficou pesado demais pro WhatsApp. Tenta um trecho menor no editor.');
  }

  /// Audio da figurinha sem conversor: .opus/.ogg pronto entra como
  /// esta (formato dos audios do WhatsApp). Outro formato nao entra.
  static Future<bool> makeSound(Draft d, String outOpus) async {
    final input = d.audioPath;
    if (input == null || !_isOpusAudio(input)) return false;
    final src = File(input);
    if (!await src.exists() || await src.length() == 0) return false;
    await src.copy(outOpus);
    return true;
  }
}

/// Pacotes do dono (painel) e da pessoa (privados), guardados no aparelho.
class LocalPacks {
  static const ownerKey = 'ownerPacks';
  static const mineKey = 'myPacks';

  static Future<List<Map<String, dynamic>>> _raw(String key) async {
    final p = await SharedPreferences.getInstance();
    try {
      return (jsonDecode(p.getString(key) ?? '[]') as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveRaw(
      String key, List<Map<String, dynamic>> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(key, jsonEncode(list));
  }

  static StickerPack _toPack(Map<String, dynamic> m, {required bool owner}) {
    final files =
        ((m['files'] as List?) ?? []).map((e) => e.toString()).toList();
    var sounds =
        ((m['sounds'] as List?) ?? []).map((e) => e.toString()).toList();
    while (sounds.length < files.length) {
      sounds.add('');
    }
    return StickerPack(
      id: m['id'].toString(),
      name: m['name'].toString(),
      category: (m['category'] ?? (owner ? 'Anime' : 'Meus pacotes'))
          .toString(),
      author: owner ? 'Benny' : 'Voce',
      files: files,
      sounds: sounds,
      animated: m['animated'] == true,
      premium: m['premium'] == true,
      price: (m['price'] as num?)?.toDouble() ?? 0,
      whatsappName: (m['whatsappName'] ?? '').toString(),
      whatsappPublisher: (m['whatsappPublisher'] ?? '').toString(),
    );
  }

  static Future<List<StickerPack>> load(String key,
      {required bool owner}) async {
    final list = await _raw(key);
    return list.map((m) => _toPack(m, owner: owner)).toList();
  }

  static Future<StickerPack> create({
    required String key,
    required bool owner,
    required String name,
    required String category,
    required List<Draft> drafts,
    bool premium = false,
    double price = 0,
    String whatsappName = '',
    String whatsappPublisher = '',
    void Function(int done, int total)? onProgress,
  }) async {
    final animated = drafts.first.animated;
    final id =
        '${owner ? 'dono' : 'meu'}-${DateTime.now().millisecondsSinceEpoch}';
    final base = await _filesDir();
    if (base.isEmpty) throw Exception('Nao achei a pasta do app.');
    final dir = Directory('$base/pacotes/$id');
    await dir.create(recursive: true);
    final files = <String>[];
    final sounds = <String>[];
    for (int i = 0; i < drafts.length; i++) {
      final d = drafts[i];
      final stem = 's${i.toString().padLeft(2, '0')}';
      if (animated) {
        final out = '${dir.path}/$stem.webp';
        await StickerMaker.makeAnimated(d, out, dir.path);
        files.add(out);
      } else {
        final out = '${dir.path}/$stem.png';
        await StickerMaker.makeStatic(d, out);
        files.add(out);
      }
      final soundOut = '${dir.path}/$stem.opus';
      final ok = await StickerMaker.makeSound(d, soundOut);
      sounds.add(ok ? soundOut : '');
      onProgress?.call(i + 1, drafts.length);
    }
    final record = {
      'id': id,
      'name': name,
      'category': category,
      'files': files,
      'sounds': sounds,
      'animated': animated,
      'premium': premium,
      'price': price,
      'whatsappName': owner ? whatsappName.trim() : '',
      'whatsappPublisher': owner ? whatsappPublisher.trim() : '',
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };
    final list = await _raw(key);
    list.insert(0, record);
    await _saveRaw(key, list);
    return _toPack(record, owner: owner);
  }

  /// So pacotes do dono: Premium/preco e a descricao que aparece
  /// no WhatsApp (nome do pacote + autor/editora).
  static Future<void> updatePremium(String id, bool premium, double price,
      {String whatsappName = '', String whatsappPublisher = ''}) async {
    final list = await _raw(ownerKey);
    for (final m in list) {
      if (m['id'] == id) {
        m['premium'] = premium;
        m['price'] = price;
        m['whatsappName'] = whatsappName.trim();
        m['whatsappPublisher'] = whatsappPublisher.trim();
      }
    }
    await _saveRaw(ownerKey, list);
  }

  static Future<void> remove(String key, String id) async {
    final list = await _raw(key);
    list.removeWhere((m) => m['id'] == id);
    await _saveRaw(key, list);
    final base = await _filesDir();
    if (base.isNotEmpty) {
      final dir = Directory('$base/pacotes/$id');
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  }
}

/// Prepara o pacote pros arquivos que o WhatsApp le e pede pra adicionar.
/// Parada vira WebP (qualidade ajustada no Android ate 100KB), animada
/// ja e WebP animado, som vai junto em .opus.
Future<void> addPackToWhatsApp(StickerPack pack) async {
  final base = await _filesDir();
  if (base.isEmpty) throw Exception('Nao achei a pasta do app.');
  final dir = Directory('$base/stickers/${pack.id}');
  await dir.create(recursive: true);
  final stickerNames = <String>[];
  final soundNames = <String>[];
  final count = pack.count.clamp(3, 30);
  for (int i = 0; i < count; i++) {
    final stem = 's${i.toString().padLeft(2, '0')}';
    final src = pack.files[i % pack.files.length];
    if (pack.animated) {
      await File(src).copy('${dir.path}/$stem.webp');
    } else {
      // PNG 512 pronto; o Android converte pra WebP no tamanho certo.
      // Pacote antigo (foto solta) e quadrado aqui, sem borda branca.
      if (src.contains('/pacotes/')) {
        await File(src).copy('${dir.path}/$stem.png');
      } else {
        await StickerMaker.makeStatic(Draft(src), '${dir.path}/$stem.png');
      }
    }
    stickerNames.add('$stem.webp');
    final sound = i < pack.sounds.length ? pack.sounds[i] : '';
    if (sound.isNotEmpty && await File(sound).exists()) {
      await File(sound).copy('${dir.path}/$stem.opus');
      soundNames.add('$stem.opus');
    } else {
      soundNames.add('');
    }
  }
  final metaFile = File('$base/stickers/metadata.json');
  Map<String, dynamic> meta = {'packs': []};
  if (await metaFile.exists()) {
    try {
      meta = Map<String, dynamic>.from(
          jsonDecode(await metaFile.readAsString()) as Map);
    } catch (_) {}
  }
  final list =
      (meta['packs'] as List? ?? []).where((e) => (e as Map)['id'] != pack.id).toList();
  list.add({
    'id': pack.id,
    'name': pack.waName,
    'publisher': pack.waPublisher,
    'tray': 'tray.png',
    'animated': pack.animated,
    'version': '${DateTime.now().millisecondsSinceEpoch}',
    'stickers': stickerNames,
    'sounds': soundNames,
  });
  meta['packs'] = list;
  await metaFile.writeAsString(jsonEncode(meta));
  await _channel.invokeMethod('addPack', {
    'packId': pack.id,
    'packName': pack.waName,
  });
}

class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  bool loading = true;
  bool logged = false;
  @override
  void initState() {
    super.initState();
    SharedInbox.start();
    _check();
  }

  Future<void> _check() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      logged = (p.getString('localEmail') ?? '').isNotEmpty;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return logged ? const Home() : Login(onDone: _check);
  }
}

Widget gradButton(String label, VoidCallback? onTap,
    {IconData? icon, bool goldButton = false}) {
  return Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
          colors: goldButton
              ? const [Color(0xFFFFD76A), Color(0xFFFF9E3D)]
              : const [blue, purple]),
      borderRadius: BorderRadius.circular(18),
      boxShadow: [
        BoxShadow(
            color: (goldButton ? gold : purple).withValues(alpha: 0.38),
            blurRadius: 18,
            offset: const Offset(0, 8)),
      ],
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[
              Icon(icon,
                  color: goldButton ? const Color(0xFF4A2E00) : Colors.white),
              const SizedBox(width: 8)
            ],
            Flexible(
              child: Text(label,
                  style: TextStyle(
                      color: goldButton
                          ? const Color(0xFF4A2E00)
                          : Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ),
    ),
  );
}

InputDecoration fieldDeco(String label, IconData icon, {Widget? suffix}) {
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: blue),
    suffixIcon: suffix,
    filled: true,
    fillColor: card.withValues(alpha: 0.88),
    labelStyle: const TextStyle(color: Colors.white60),
    border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide:
            BorderSide(color: Colors.white.withValues(alpha: 0.08))),
    enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide:
            BorderSide(color: Colors.white.withValues(alpha: 0.08))),
    focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: purple, width: 1.6)),
  );
}

class Login extends StatefulWidget {
  final VoidCallback onDone;
  const Login({super.key, required this.onDone});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool show = false;
  bool register = true;
  bool busy = false;
  String? error;

  Future<void> _go() async {
    final mail = email.text.trim().toLowerCase();
    final password = pass.text;
    if (!mail.contains('@') || !mail.contains('.')) {
      setState(() => error = 'Coloca um e-mail valido.');
      return;
    }
    if (password.length < 4) {
      setState(() => error = 'A senha precisa de pelo menos 4 caracteres.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (register) {
        if (await LocalAccount.exists(mail)) {
          setState(() =>
              error = 'Essa conta ja existe neste aparelho. Entra com sua senha.');
          return;
        }
        await LocalAccount.create(mail, password);
      } else {
        if (!await LocalAccount.exists(mail)) {
          setState(() =>
              error = 'Conta nao achada neste aparelho. Cria uma conta pra entrar.');
          return;
        }
        if (!await LocalAccount.check(mail, password)) {
          setState(() => error = 'E-mail ou senha errados.');
          return;
        }
      }
      await LocalAccount.startSession(mail);
      widget.onDone();
    } catch (_) {
      setState(() => error = 'Nao deu agora. Tenta de novo daqui a pouco.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: WispBackground(
        child: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 30),
          Row(children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [blue, purple, pink]),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                      color: purple.withValues(alpha: 0.45),
                      blurRadius: 22,
                      offset: const Offset(0, 10)),
                ],
              ),
              child: const Icon(Icons.emoji_emotions_outlined,
                  color: Colors.white, size: 34),
            ),
            const SizedBox(width: 14),
            const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('WispSticker',
                  style: TextStyle(
                      fontSize: 34, fontWeight: FontWeight.w900, color: blue)),
              Text('by: Benny', style: TextStyle(color: Colors.white54)),
            ]),
          ]),
          const SizedBox(height: 16),
          const Text('Pacotes de figurinhas pra galera, direto no seu WhatsApp.',
              style: TextStyle(fontSize: 16, color: Colors.white70, height: 1.35)),
          const SizedBox(height: 30),
          Text(register ? 'Criar conta' : 'Entrar',
              style:
                  const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: fieldDeco('E-mail', Icons.mail_outline)),
          const SizedBox(height: 14),
          TextField(
            controller: pass,
            obscureText: !show,
            decoration: fieldDeco('Senha', Icons.lock_outline,
                suffix: IconButton(
                  icon: Icon(show ? Icons.visibility : Icons.visibility_off,
                      color: blue),
                  onPressed: () => setState(() => show = !show),
                )),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!, style: const TextStyle(color: Colors.orangeAccent)),
          ],
          const SizedBox(height: 20),
          gradButton(
              busy ? 'Aguarda...' : (register ? 'Criar conta' : 'Entrar'),
              busy ? null : _go,
              icon: Icons.login),
          TextButton(
            onPressed: () => setState(() {
              register = !register;
              show = false;
              error = null;
            }),
            child: Text(register ? 'Ja tenho conta, entrar' : 'Criar conta nova'),
          ),
          const Text('Sua conta fica guardada neste aparelho.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white38, fontSize: 13)),
        ]),
        ),
      ),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  List<StickerPack> packs = [];
  List<StickerPack> mine = [];
  String query = '';
  String category = 'Tudo';
  bool isOwner = false;
  bool premium = false;
  bool loading = true;
  String email = '';
  double packPrice = WispConfig.premiumPackPrice;
  final Set<String> unlocked = {};
  bool _openingShared = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SharedInbox.pending.addListener(_openSharedIfAny);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SharedInbox.pending.removeListener(_openSharedIfAny);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) SharedInbox.refresh();
  }

  /// Compartilhou do WhatsApp (ou de outro app): abre direto na
  /// criacao do pacote com as midias ja carregadas. Se for o dono,
  /// abre como pacote do dono (Normal ou Premium com preco).
  Future<void> _openSharedIfAny() async {
    if (_openingShared || loading || !mounted) return;
    final batch = SharedInbox.pending.value;
    if (batch == null) return;
    SharedInbox.pending.value = null;
    if (batch.paths.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Nao deu pra ler ${batch.total} midia(s) compartilhada(s). Tenta compartilhar de novo, ou escolhe pelo botao Criar figurinhas.${batch.diag.isEmpty ? '' : '\nDetalhe: ${batch.diag}'}')));
      return;
    }
    _openingShared = true;
    try {
      final created = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
              builder: (_) => PackBuilder(
                    owner: isOwner,
                    sharedPaths: batch.paths,
                    sharedTotal: batch.total,
                    sharedFailed: batch.failed,
                  )));
      if (created == true) await _load();
    } finally {
      _openingShared = false;
    }
    if (mounted && SharedInbox.pending.value != null) {
      _openSharedIfAny();
    }
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final mail = await LocalAccount.currentEmail();
    email = mail;
    isOwner = (p.getBool('isOwner') ?? false) || mail == WispConfig.ownerEmail;
    mine = await LocalPacks.load(LocalPacks.mineKey, owner: false);
    packs = await LocalPacks.load(LocalPacks.ownerKey, owner: true);
    premium = await Premium.isPremium(mail);
    packPrice = await Premium.packPrice();
    unlocked.clear();
    for (final pack in packs) {
      if (await Premium.isPackUnlocked(mail, pack)) unlocked.add(pack.id);
    }
    if (mounted) setState(() => loading = false);
    _openSharedIfAny();
  }

  List<String> get categories {
    final set = <String>{'Tudo', 'Premium', 'Meus pacotes'};
    for (final p in packs) {
      set.add(p.category);
    }
    return set.toList();
  }

  List<StickerPack> get visible {
    var list = category == 'Meus pacotes' ? mine : packs;
    if (category == 'Premium') {
      list = list.where((p) => p.premium).toList();
    } else if (category != 'Tudo' && category != 'Meus pacotes') {
      list = list.where((p) => p.category == category).toList();
    }
    final q = _norm(query);
    if (q.isNotEmpty) {
      final seen = <String>{};
      list = [...mine, ...packs]
          .where((p) => seen.add(p.id))
          .where((p) =>
              _norm(p.name).contains(q) ||
                  _norm(p.category).contains(q) ||
                  (p.premium && 'premium'.contains(q)))
          .toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WispSticker',
            style: TextStyle(fontWeight: FontWeight.w900, color: blue)),
        actions: [
          if (isOwner)
            IconButton(
              icon: const Icon(Icons.shield_outlined, color: purple),
              tooltip: 'Painel do dono',
              onPressed: () async {
                await Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const OwnerPanel()));
                _load();
              },
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (v) async {
              if (v == 'config') {
                await Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SettingsPage()));
                _load();
              } else if (v == 'creditos') {
                showAboutDialog(
                    context: context,
                    applicationName: 'WispSticker',
                    applicationVersion: WispConfig.version,
                    children: const [
                      Text(
                          'Feito por Benny.\n\nAs figurinhas sao as que voce coloca: foto e gif do seu celular, com editor de recorte e formas, sem borda branca. Tambem da pra segurar nas figurinhas no WhatsApp, compartilhar e escolher o WispSticker: ele abre direto na criacao do pacote, ate 15 por pacote, e figurinha animada compartilhada continua animada. Video da galeria nao vira figurinha dentro do app, pra ele ficar leve.\n\nFigurinha com audio: da sim. No editor de cada figurinha voce escolhe um audio .opus (o formato dos audios do WhatsApp) e ele toca quando a pessoa aperta a figurinha. Precisa do WhatsApp atualizado; em versao antiga o pacote entra sem som.')
                    ]);
              } else if (v == 'sair') {
                final p = await SharedPreferences.getInstance();
                await p.remove('localEmail');
                await p.remove('isOwner');
                if (mounted) {
                  Navigator.pushReplacement(context,
                      MaterialPageRoute(builder: (_) => const Gate()));
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'config', child: Text('Configuracoes e Premium')),
              PopupMenuItem(value: 'creditos', child: Text('Creditos')),
              PopupMenuItem(value: 'sair', child: Text('Sair da conta')),
            ],
          ),
        ],
      ),
      floatingActionButton: Column(mainAxisSize: MainAxisSize.min, children: [
        FloatingActionButton.small(
          heroTag: 'canal',
          backgroundColor: purple,
          tooltip: 'Canal do criador',
          onPressed: () async {
            final ok = await launchUrl(Uri.parse(WispConfig.channelUrl),
                mode: LaunchMode.externalApplication);
            if (!ok && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Nao deu pra abrir o canal agora.')));
            }
          },
          child: const Icon(Icons.campaign, color: Colors.white, size: 18),
        ),
        const SizedBox(height: 10),
        FloatingActionButton.extended(
          heroTag: 'criar',
          backgroundColor: blue,
          onPressed: () async {
            final created = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                    builder: (_) => const PackBuilder(owner: false)));
            if (created == true) _load();
          },
          icon: const Icon(Icons.add, color: Colors.white),
          label: const Text('Criar figurinhas',
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        ),
      ]),
      body: WispBackground(
        child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: wispCard(radius: 24),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [blue, purple, pink]),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.auto_awesome,
                    color: Colors.white, size: 27),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          isOwner
                              ? 'Suas figurinhas, do seu jeito'
                              : 'Figurinhas pra galera',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 3),
                      Text(
                          premium
                              ? 'Premium sem anuncios ativado'
                              : 'Escolhe um pacote e adiciona no WhatsApp',
                          style: const TextStyle(
                              color: Colors.white60, fontSize: 13)),
                    ]),
              ),
              if (premium) premiumBadge(label: 'SEM ANUNCIOS'),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => query = v),
            decoration:
                fieldDeco('Buscar pacote, anime, premium...', Icons.search),
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: categories
                  .map((c) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(c),
                          selected: category == c,
                          selectedColor: purple,
                          onSelected: (_) => setState(() => category = c),
                        ),
                      ))
                  .toList()),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : visible.isEmpty
                  ? _emptyState()
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: 0.82),
                      itemCount: visible.length,
                      itemBuilder: (_, i) =>
                          RiseIn(index: i, child: _packCard(visible[i])),
                    ),
        ),
        if (!premium)
          Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: card.withValues(alpha: 0.92),
              border: Border(
                  top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08))),
            ),
            child: const Text('Espaco de anuncio',
                style: TextStyle(color: Colors.white38)),
          ),
        ]),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [blue, purple]),
              borderRadius: BorderRadius.circular(26),
            ),
            child: const Icon(Icons.emoji_emotions_outlined,
                color: Colors.white, size: 46),
          ),
          const SizedBox(height: 18),
          const Text('Nenhum pacote ainda',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(
            isOwner
                ? 'Voce coloca as figurinhas: foto ou gif, no painel do dono, no botao Criar figurinhas ou compartilhando do WhatsApp pro WispSticker.'
                : 'Cria seu primeiro pacote com foto ou gif do seu celular, ou compartilha figurinhas do WhatsApp pro WispSticker.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60),
          ),
        ]),
      ),
    );
  }

  Widget _packCard(StickerPack pack) {
    final locked = pack.premium && !unlocked.contains(pack.id);
    final price = pack.price > 0 ? pack.price : packPrice;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () async {
        final deleted = await Navigator.push<bool>(
            context, MaterialPageRoute(builder: (_) => PackPage(pack: pack)));
        await _load();
        if (deleted == true && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('Pacote "${pack.name}" apagado.')));
        }
      },
      child: Container(
        decoration: wispCard(premium: pack.premium),
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: _stickerImage(pack, 0),
                ),
              ),
              if (pack.premium)
                Positioned(left: 7, top: 7, child: premiumBadge()),
              if (mine.any((p) => p.id == pack.id))
                Positioned(
                  right: 4,
                  top: 4,
                  child: Material(
                    color: Colors.black54,
                    shape: const CircleBorder(),
                    child: IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: Colors.redAccent, size: 19),
                      tooltip: 'Apagar meu pacote',
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        if (!await confirmDeletePack(context, pack) ||
                            !mounted) {
                          return;
                        }
                        await LocalPacks.remove(
                            LocalPacks.mineKey, pack.id);
                        await _load();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(
                                      'Pacote "${pack.name}" apagado.')));
                        }
                      },
                    ),
                  ),
                ),
              if (locked)
                Positioned(
                  right: 7,
                  top: 7,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                        color: Colors.black54, shape: BoxShape.circle),
                    child: const Icon(Icons.lock, color: gold, size: 16),
                  ),
                ),
              if (pack.animated || pack.hasSound)
                Positioned(
                  right: 7,
                  bottom: 7,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(999)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (pack.animated)
                        const Icon(Icons.gif_box_outlined,
                            color: Colors.white, size: 14),
                      if (pack.hasSound) ...[
                        const SizedBox(width: 3),
                        const Icon(Icons.volume_up,
                            color: Colors.white, size: 14),
                      ],
                    ]),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 9),
          Text(pack.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 2),
          Text(
              '${pack.category} - ${pack.count} figurinhas'
              '${pack.animated ? ' - animadas' : ''}'
              '${pack.hasSound ? ' - com som' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
          if (pack.premium) ...[
            const SizedBox(height: 5),
            Text(locked ? money(price) : 'Liberado pra voce',
                style: TextStyle(
                    color: locked ? gold : Colors.greenAccent,
                    fontWeight: FontWeight.w900,
                    fontSize: 13)),
          ],
        ]),
      ),
    );
  }
}

Widget _stickerImage(StickerPack pack, int index) {
  final data = pack.files[index % pack.files.length];
  return Container(
    color: const Color(0xFF101736),
    padding: const EdgeInsets.all(6),
    child: Image.file(File(data),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image_outlined, color: Colors.white38)),
  );
}

/// Caixa de pagamento Pix: copia e cola + chave, igual ao WisPainel.
class PixBox extends StatelessWidget {
  final double amount;
  final String title;
  const PixBox({super.key, required this.amount, required this.title});

  String get payload => pixPayload(
      key: WispConfig.pixKey,
      name: WispConfig.pixName,
      city: WispConfig.pixCity,
      amount: amount);

  Future<void> _copy(BuildContext context, String text, String done) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(done)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: wispCard(radius: 24, premium: true),
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [blue, purple]),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.pix, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w900)),
          ),
          Text(money(amount),
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w900, color: gold)),
        ]),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: SelectableText(payload,
              style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: Colors.white70,
                  height: 1.35)),
        ),
        const SizedBox(height: 14),
        gradButton('Copiar codigo Pix',
            () => _copy(context, payload, 'Codigo Pix copiado'),
            icon: Icons.copy),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () =>
                _copy(context, WispConfig.pixKey, 'Chave Pix copiada'),
            icon: const Icon(Icons.key_outlined),
            label: const Text('Copiar chave Pix'),
          ),
        ),
      ]),
    );
  }
}

/// Comprar pacote premium: Pix direto, depois codigo de liberacao
/// que o dono gera no painel dele com o e-mail da conta.
class BuyPackPage extends StatefulWidget {
  final StickerPack pack;
  final double price;
  const BuyPackPage({super.key, required this.pack, required this.price});
  @override
  State<BuyPackPage> createState() => _BuyPackPageState();
}

class _BuyPackPageState extends State<BuyPackPage> {
  final code = TextEditingController();
  String email = '';
  String? msg;
  bool done = false;

  @override
  void initState() {
    super.initState();
    LocalAccount.currentEmail().then((v) {
      if (mounted) setState(() => email = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pack = widget.pack;
    return Scaffold(
      appBar: AppBar(title: const Text('Pacote Premium')),
      body: WispBackground(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            SizedBox(
              width: 76,
              height: 76,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: _stickerImage(pack, 0),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pack.name,
                        style: const TextStyle(
                            fontSize: 21, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text('${pack.category} - ${pack.count} figurinhas',
                        style: const TextStyle(color: Colors.white60)),
                    const SizedBox(height: 7),
                    premiumBadge(),
                  ]),
            ),
          ]),
          const SizedBox(height: 20),
          if (done)
            Container(
              decoration: wispCard(radius: 24),
              padding: const EdgeInsets.all(20),
              child: const Column(children: [
                Icon(Icons.check_circle, color: Colors.greenAccent, size: 52),
                SizedBox(height: 12),
                Text('Pacote liberado!',
                    style:
                        TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                SizedBox(height: 6),
                Text('Volta no pacote e adiciona no seu WhatsApp.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70)),
              ]),
            )
          else ...[
            PixBox(amount: widget.price, title: 'Pagar com Pix'),
            const SizedBox(height: 16),
            Container(
              decoration: wispCard(radius: 24),
              padding: const EdgeInsets.all(18),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    sectionTitle('Ja pagou?',
                        sub:
                            'Manda o comprovante e o e-mail da sua conta ($email) pro Benny. Ele libera no painel dele e te manda o codigo.',
                        icon: Icons.vpn_key_outlined),
                    const SizedBox(height: 14),
                    TextField(
                      controller: code,
                      textCapitalization: TextCapitalization.characters,
                      decoration: fieldDeco(
                          'Codigo de liberacao (WISP-XXXX-XXXX)',
                          Icons.vpn_key_outlined),
                    ),
                    if (msg != null) ...[
                      const SizedBox(height: 10),
                      Text(msg!,
                          style: const TextStyle(color: Colors.orangeAccent)),
                    ],
                    const SizedBox(height: 14),
                    gradButton('Liberar pacote', () async {
                      final ok =
                          await Premium.redeemPack(email, pack, code.text);
                      if (ok) {
                        await SalesLog.add('pacote_premium', email, pack.name,
                            widget.price, 'liberado');
                      }
                      setState(() {
                        done = ok;
                        msg = ok
                            ? null
                            : 'Codigo nao confere com o e-mail desta conta e este pacote.';
                      });
                    }, icon: Icons.lock_open, goldButton: true),
                  ]),
            ),
          ],
        ]),
      ),
    );
  }
}


/// Confirmacao antes de apagar um pacote (proprio ou do dono),
/// pra nao apagar sem querer.
Future<bool> confirmDeletePack(BuildContext context, StickerPack pack) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('Apagar pacote?'),
      content: Text(
          'Apagar "${pack.name}" (${pack.count} figurinhas) do WispSticker? '
          'Isso apaga o pacote e os arquivos dele neste aparelho e nao tem volta. '
          'Se ele ja foi adicionado no WhatsApp, ele continua la.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar')),
        TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apagar',
                style: TextStyle(
                    color: Colors.redAccent, fontWeight: FontWeight.w900))),
      ],
    ),
  );
  return ok == true;
}

class PackPage extends StatefulWidget {
  final StickerPack pack;
  const PackPage({super.key, required this.pack});
  @override
  State<PackPage> createState() => _PackPageState();
}

class _PackPageState extends State<PackPage> {
  bool busy = false;
  bool locked = false;
  bool isMine = false;
  bool deleting = false;
  double price = WispConfig.premiumPackPrice;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final email = await LocalAccount.currentEmail();
    final general = await Premium.packPrice();
    final open = await Premium.isPackUnlocked(email, widget.pack);
    final mine = await LocalPacks.load(LocalPacks.mineKey, owner: false);
    if (mounted) {
      setState(() {
        isMine = mine.any((p) => p.id == widget.pack.id);
        locked = !open;
        price = widget.pack.price > 0 ? widget.pack.price : general;
      });
    }
  }

  Future<void> _deleteMine() async {
    if (!await confirmDeletePack(context, widget.pack) || !mounted) return;
    setState(() => deleting = true);
    try {
      await LocalPacks.remove(LocalPacks.mineKey, widget.pack.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => deleting = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Nao deu pra apagar o pacote. Tenta de novo.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pack = widget.pack;
    return Scaffold(
      appBar: AppBar(
          title: Text(pack.name,
              style: const TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            if (isMine)
              IconButton(
                icon: const Icon(Icons.delete_outline,
                    color: Colors.redAccent),
                tooltip: 'Apagar meu pacote',
                onPressed: deleting ? null : _deleteMine,
              ),
          ]),
      body: WispBackground(
        child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: [
            Expanded(
              child: Text(
                  '${pack.category} - por ${pack.waPublisher} - ${pack.count} figurinhas'
                  '${pack.animated ? ' animadas' : ''}'
                  '${pack.hasSound ? ' - com som ao apertar' : ''}',
                  style: const TextStyle(color: Colors.white60)),
            ),
            if (pack.premium) premiumBadge(),
          ]),
        ),
        if (locked)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: wispCard(radius: 18, premium: true),
              child: Row(children: [
                const Icon(Icons.lock, color: gold),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      'Previa do pacote Premium. Libera por ${money(price)} pra adicionar no WhatsApp.',
                      style: const TextStyle(
                          color: Colors.white70, height: 1.3)),
                ),
              ]),
            ),
          ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10),
            itemCount: pack.count,
            itemBuilder: (_, i) => RiseIn(
              index: i,
              child: Stack(children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: locked && i >= 3
                      ? ImageFiltered(
                          imageFilter:
                              ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
                          child: _stickerImage(pack, i),
                        )
                      : _stickerImage(pack, i),
                ),
              ),
              if (locked && i >= 3)
                const Positioned.fill(
                  child: Center(
                      child: Icon(Icons.lock, color: gold, size: 26)),
                ),
              if (i < pack.sounds.length && pack.sounds[i].isNotEmpty)
                const Positioned(
                  right: 6,
                  bottom: 6,
                  child: Icon(Icons.volume_up, color: blue, size: 20),
                ),
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
          locked
              ? gradButton('Comprar pacote - ${money(price)}', () async {
                  final email = await LocalAccount.currentEmail();
                  await SalesLog.add('pacote_premium', email, pack.name,
                      price, 'pedido');
                  if (!context.mounted) return;
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              BuyPackPage(pack: pack, price: price)));
                  _check();
                }, icon: Icons.workspace_premium, goldButton: true)
              : gradButton(
            busy ? 'Preparando...' : 'Adicionar ao WhatsApp',
            busy
                ? null
                : () async {
                    setState(() => busy = true);
                    try {
                      await addPackToWhatsApp(pack);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Confirma no WhatsApp pra salvar o pacote.')));
                      }
                    } catch (_) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Nao deu pra preparar o pacote. Tenta de novo.')));
                      }
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            icon: Icons.chat_bubble_outline,
          ),
          if (isMine) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: deleting ? null : _deleteMine,
                icon: const Icon(Icons.delete_outline,
                    color: Colors.redAccent),
                label: Text(deleting ? 'Apagando...' : 'Apagar meu pacote',
                    style: const TextStyle(
                        color: Colors.redAccent,
                        fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 13)),
              ),
            ),
          ],
          ]),
        ),
        ]),
      ),
    );
  }
}

/// Editor de uma figurinha: forma do recorte, zoom, posicao,
/// trecho do gif/animada e audio .opus opcional. Sem borda branca.
class StickerEditor extends StatefulWidget {
  final Draft draft;
  const StickerEditor({super.key, required this.draft});
  @override
  State<StickerEditor> createState() => _StickerEditorState();
}

class _StickerEditorState extends State<StickerEditor> {
  double? duration;
  bool pickingAudio = false;

  Draft get d => widget.draft;

  @override
  void initState() {
    super.initState();
    if (d.animated) {
      StickerMaker.durationOf(d.source).then((v) {
        if (mounted) setState(() => duration = v);
      });
    }
  }

  Future<void> _pickAudio() async {
    setState(() => pickingAudio = true);
    try {
      final path = await _channel.invokeMethod<String>('pickAudio');
      if (path != null && path.isNotEmpty && mounted) {
        if (!_isOpusAudio(path)) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Esse audio nao e .opus. Pra figurinha com som, escolhe um audio .opus (o formato dos audios do WhatsApp).')));
          return;
        }
        setState(() => d.audioPath = path);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Nao deu pra escolher o audio agora.')));
      }
    } finally {
      if (mounted) setState(() => pickingAudio = false);
    }
  }

  Widget _preview() {
    final Widget media = Image.file(File(d.source),
        fit: d.shape == 'inteira' ? BoxFit.contain : BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image_outlined, color: Colors.white38));
    return AspectRatio(
      aspectRatio: 1,
      child: GestureDetector(
        onScaleUpdate: (details) {
          setState(() {
            d.zoom = (d.zoom * details.scale).clamp(1.0, 3.0);
            d.offX = (d.offX - details.focalPointDelta.dx / 140)
                .clamp(-1.0, 1.0);
            d.offY = (d.offY - details.focalPointDelta.dy / 140)
                .clamp(-1.0, 1.0);
          });
        },
        child: ClipPath(
          clipper: _ShapeClipper(d.shape),
          child: Container(
            color: const Color(0xFF101736),
            child: Transform.scale(
              scale: d.zoom,
              child: Transform.translate(
                offset: Offset(-d.offX * 40, -d.offY * 40),
                child: SizedBox.expand(child: media),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxStart = duration == null
        ? 0.0
        : math.max(0.0, math.min(duration! - 0.5, 30.0));
    return Scaffold(
      appBar: AppBar(title: const Text('Editar figurinha')),
      body: WispBackground(
        child: ListView(padding: const EdgeInsets.all(16), children: [
        _preview(),
        const SizedBox(height: 8),
        const Text('Arrasta pra posicionar e pinca pra dar zoom.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 13)),
        const SizedBox(height: 16),
        const Text('Forma do recorte',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: shapes.entries
              .map((e) => ChoiceChip(
                    label: Text(e.value),
                    selected: d.shape == e.key,
                    selectedColor: purple,
                    onSelected: (_) => setState(() => d.shape = e.key),
                  ))
              .toList(),
        ),
        const SizedBox(height: 16),
        Row(children: [
          const Text('Zoom', style: TextStyle(fontWeight: FontWeight.w700)),
          Expanded(
            child: Slider(
              value: d.zoom,
              min: 1,
              max: 3,
              activeColor: purple,
              onChanged: (v) => setState(() => d.zoom = v),
            ),
          ),
        ]),
        if (d.animated) ...[
          const SizedBox(height: 8),
          const Text('Trecho da animacao (maximo 10 segundos)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          if (duration != null)
            Text('Duracao total: ${duration!.toStringAsFixed(1)}s',
                style: const TextStyle(color: Colors.white54, fontSize: 13)),
          Row(children: [
            const Text('Comeca em'),
            Expanded(
              child: Slider(
                value: d.start.clamp(0.0, maxStart == 0 ? 0.0 : maxStart),
                min: 0,
                max: maxStart == 0 ? 0.1 : maxStart,
                activeColor: blue,
                onChanged: maxStart == 0
                    ? null
                    : (v) => setState(() => d.start = v),
              ),
            ),
            Text('${d.start.toStringAsFixed(1)}s'),
          ]),
          Row(children: [
            const Text('Dura'),
            Expanded(
              child: Slider(
                value: d.seconds,
                min: 1,
                max: 10,
                divisions: 9,
                activeColor: blue,
                onChanged: (v) => setState(() => d.seconds = v),
              ),
            ),
            Text('${d.seconds.round()}s'),
          ]),
        ],
        const SizedBox(height: 16),
        const Text('Audio da figurinha (opcional)',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 6),
        const Text(
            'O som toca quando a pessoa aperta a figurinha no WhatsApp. Escolhe um audio .opus curto, de preferencia ate 10 segundos (o formato dos audios do WhatsApp).',
            style: TextStyle(color: Colors.white60, fontSize: 13)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: pickingAudio ? null : _pickAudio,
              icon: const Icon(Icons.library_music_outlined),
              label: Text(d.audioPath != null
                  ? 'Trocar audio .opus'
                  : 'Escolher audio .opus do celular'),
            ),
          ),
          if (d.audioPath != null)
            IconButton(
              icon: const Icon(Icons.close, color: Colors.redAccent),
              tooltip: 'Tirar audio',
              onPressed: () => setState(() => d.audioPath = null),
            ),
        ]),
        if (d.audioPath != null)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Row(children: [
              Icon(Icons.volume_up, color: blue, size: 18),
              SizedBox(width: 6),
              Text('Audio escolhido pra essa figurinha',
                  style: TextStyle(color: Colors.white70)),
            ]),
          ),
        const SizedBox(height: 22),
        gradButton('Pronto', () => Navigator.pop(context),
            icon: Icons.check),
        ]),
      ),
    );
  }
}

class _ShapeClipper extends CustomClipper<Path> {
  final String shape;
  _ShapeClipper(this.shape);
  @override
  Path getClip(Size size) => shapePath(shape, size);
  @override
  bool shouldReclip(_ShapeClipper old) => old.shape != shape;
}

/// Montar pacote: vale pro criar (privado) e pro painel do dono.
/// Foto e gif (video da galeria nao entra); pacote ou so parado ou so animado, como o
/// WhatsApp exige. Cada figurinha abre no editor.
class PackBuilder extends StatefulWidget {
  final bool owner;
  final List<String> sharedPaths;
  final int sharedTotal;
  final int sharedFailed;
  const PackBuilder({
    super.key,
    required this.owner,
    this.sharedPaths = const [],
    this.sharedTotal = 0,
    this.sharedFailed = 0,
  });
  @override
  State<PackBuilder> createState() => _PackBuilderState();
}

class _PackBuilderState extends State<PackBuilder> {
  final name = TextEditingController();
  final category = TextEditingController(text: 'Anime');
  final packPriceField = TextEditingController();
  final waNameField = TextEditingController();
  final waPublisherField = TextEditingController(text: 'Benny');
  bool premiumPack = false;
  List<Draft> drafts = [];
  bool busy = false;
  String? msg;

  @override
  void initState() {
    super.initState();
    if (widget.sharedPaths.isNotEmpty) {
      final videos = widget.sharedPaths.where(_isVideoSource).length;
      drafts = widget.sharedPaths
          .where((e) => !_isVideoSource(e))
          .take(15)
          .map((e) => Draft(e))
          .toList();
      if (widget.sharedFailed > 0) {
        msg =
            '${widget.sharedFailed} de ${widget.sharedTotal} midia(s) nao deu pra ler, carreguei as outras. Da pra completar pelo botao de escolher.';
      } else if (videos > 0) {
        msg = videoWarning;
      } else if (widget.sharedTotal > 15) {
        msg =
            'Veio ${widget.sharedTotal} midias no compartilhamento. Usei as 15 primeiras, que e o maximo por pacote.';
      } else if (drafts.length < 3) {
        msg =
            'Recebi ${drafts.length} midia(s). Escolhe mais pra fechar pelo menos 3 figurinhas.';
      }
      _prepare(drafts);
    }
  }

  /// Descobre figurinha animada compartilhada em WebP.
  Future<void> _prepare(List<Draft> news) async {
    for (final d in news) {
      if (!d.animated && await _isAnimatedWebp(d.source)) {
        d.animated = true;
        if (mounted) setState(() {});
      }
    }
  }

  Future<void> _pick() async {
    final room = 15 - drafts.length;
    if (room <= 0) {
      setState(() => msg = 'O maximo e 15 figurinhas por pacote.');
      return;
    }
    // So foto e gif: video da galeria nao vira figurinha no app leve.
    final picked = await ImagePicker().pickMultiImage();
    if (picked.isEmpty) return;
    final videos = picked.where((e) => _isVideoSource(e.path)).length;
    final usable = picked.where((e) => !_isVideoSource(e.path)).toList();
    final news = usable.take(room).map((e) => Draft(e.path)).toList();
    setState(() {
      drafts = [...drafts, ...news];
      if (videos > 0) {
        msg = videoWarning;
      } else if (usable.length > room) {
        msg =
            'O maximo e 15 figurinhas por pacote. Usei as $room primeiras que faltavam.';
      }
    });
    _prepare(news);
  }

  bool get mixed =>
      drafts.any((d) => d.animated) && drafts.any((d) => !d.animated);

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => msg = 'Coloca o nome do pacote.');
      return;
    }
    if (drafts.length < 3) {
      setState(() => msg = 'Escolhe pelo menos 3 figurinhas.');
      return;
    }
    if (drafts.length > 15) {
      setState(() => msg = 'O maximo e 15 figurinhas por pacote.');
      return;
    }
    if (drafts.any(
        (d) => d.audioPath != null && !_isOpusAudio(d.audioPath!))) {
      setState(() => msg =
          'Tem figurinha com audio que nao e .opus. Troca por um audio .opus no editor dela, ou tira o audio.');
      return;
    }
    if (mixed) {
      setState(() => msg =
          'O WhatsApp nao mistura figurinha parada com animada no mesmo pacote. Faz um pacote so de fotos e outro so de gifs/animadas.');
      return;
    }
    setState(() {
      busy = true;
      msg = 'Preparando figurinha 1 de ${drafts.length}...';
    });
    try {
      final pack = await LocalPacks.create(
        key: widget.owner ? LocalPacks.ownerKey : LocalPacks.mineKey,
        owner: widget.owner,
        name: name.text.trim(),
        category: widget.owner
            ? (category.text.trim().isEmpty ? 'Anime' : category.text.trim())
            : 'Meus pacotes',
        drafts: drafts,
        whatsappName: widget.owner ? waNameField.text : '',
        whatsappPublisher: widget.owner ? waPublisherField.text : '',
        premium: widget.owner && premiumPack,
        price: widget.owner && premiumPack
            ? (double.tryParse(
                    packPriceField.text.trim().replaceAll(',', '.')) ??
                0)
            : 0,
        onProgress: (done, total) {
          if (mounted && done < total) {
            setState(() =>
                msg = 'Preparando figurinha ${done + 1} de $total...');
          }
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(widget.owner
                ? 'Pacote "${pack.name}" ${pack.premium ? 'Premium ' : ''}entrou no catalogo deste aparelho.'
                : 'Pacote salvo neste aparelho, so pra voce.')));
        Navigator.pop(context, true);
      }
    } catch (e) {
      setState(() => msg =
          'Nao deu pra salvar. ${e.toString().replaceAll('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _draftTile(int i) {
    final d = drafts[i];
    final Widget media = Image.file(File(d.source),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image_outlined, color: Colors.white38));
    return InkWell(
      onTap: () async {
        await Navigator.push(context,
            MaterialPageRoute(builder: (_) => StickerEditor(draft: d)));
        if (mounted) setState(() {});
      },
      child: Stack(children: [
        Positioned.fill(
          child: ClipPath(
            clipper: _ShapeClipper(d.shape),
            child: Container(color: const Color(0xFF101736), child: media),
          ),
        ),
        Positioned(
          left: 4,
          bottom: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.edit_outlined, size: 13, color: Colors.white),
              const SizedBox(width: 3),
              Text(shapes[d.shape] ?? '',
                  style: const TextStyle(color: Colors.white, fontSize: 11)),
              if (d.animated) ...[
                const SizedBox(width: 5),
                const Icon(Icons.gif_box_outlined,
                    size: 14, color: Colors.white),
              ],
              if (d.audioPath != null) ...[
                const SizedBox(width: 3),
                const Icon(Icons.volume_up, size: 14, color: Colors.white),
              ],
            ]),
          ),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: InkWell(
            onTap: () => setState(() => drafts.removeAt(i)),
            child: Container(
              decoration: const BoxDecoration(
                  color: Colors.black54, shape: BoxShape.circle),
              padding: const EdgeInsets.all(4),
              child: const Icon(Icons.close, size: 16, color: Colors.white),
            ),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.owner
              ? 'Novo pacote do dono'
              : (widget.sharedPaths.isNotEmpty
                  ? 'Pacote compartilhado'
                  : 'Criar minhas figurinhas'))),
      body: WispBackground(
        child: ListView(padding: const EdgeInsets.all(16), children: [
        if (widget.sharedPaths.isNotEmpty) ...[
          Container(
            decoration: wispCard(radius: 20),
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [blue, purple]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.share_outlined,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${drafts.length} midia(s) recebida(s) pelo compartilhamento. Da o nome do pacote, toca numa figurinha pra editar a forma e salva.',
                  style: const TextStyle(color: Colors.white70, height: 1.35),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
        ],
        TextField(
            controller: name,
            decoration: fieldDeco('Nome do pacote', Icons.label_outline)),
        if (widget.owner) ...[
          const SizedBox(height: 12),
          TextField(
              controller: category,
              decoration: fieldDeco(
                  'Categoria (Anime, Meses, Fofas...)',
                  Icons.category_outlined)),
          const SizedBox(height: 12),
          TextField(
              controller: waNameField,
              decoration: fieldDeco(
                  'Descricao no WhatsApp (vazio: WispSticker - nome)',
                  Icons.chat_outlined)),
          const SizedBox(height: 12),
          TextField(
              controller: waPublisherField,
              decoration: fieldDeco(
                  'Autor/editora no WhatsApp', Icons.person_outline)),
          const SizedBox(height: 6),
          const Text(
              'So voce, dono, edita a descricao que aparece na figurinha no WhatsApp.',
              style: TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(height: 16),
          Container(
            decoration: wispCard(radius: 20, premium: premiumPack),
            padding: const EdgeInsets.all(14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Tipo do pacote',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Normal'),
                        avatar: const Icon(Icons.emoji_emotions_outlined,
                            size: 17),
                        selected: !premiumPack,
                        selectedColor: purple,
                        onSelected: (_) =>
                            setState(() => premiumPack = false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Premium'),
                        avatar: const Icon(Icons.workspace_premium,
                            size: 17, color: gold),
                        selected: premiumPack,
                        selectedColor: purple,
                        onSelected: (_) =>
                            setState(() => premiumPack = true),
                      ),
                    ),
                  ]),
                  if (premiumPack) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: packPriceField,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      decoration: fieldDeco(
                          'Preco deste pacote (R\$) - vazio usa o preco geral',
                          Icons.payments_outlined),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                        'Aparece com selo Premium e previa. Pra comprar, a pessoa paga no Pix e voce libera no painel.',
                        style:
                            TextStyle(color: Colors.white60, fontSize: 13)),
                  ],
                ]),
          ),
        ],
        const SizedBox(height: 16),
        gradButton('Escolher foto ou gif (${drafts.length})', _pick,
            icon: Icons.photo_library_outlined),
        const SizedBox(height: 6),
        const Text(
            'Minimo 3, maximo 15 por pacote. Toca numa figurinha pra editar: forma, zoom, trecho e audio, sem borda branca. Pacote parado e pacote animado sao separados.',
            style: TextStyle(color: Colors.white54, fontSize: 13)),
        const SizedBox(height: 12),
        if (drafts.isNotEmpty)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10),
            itemCount: drafts.length,
            itemBuilder: (_, i) => _draftTile(i),
          ),
        if (msg != null) ...[
          const SizedBox(height: 12),
          Text(msg!, style: const TextStyle(color: Colors.orangeAccent)),
        ],
        const SizedBox(height: 14),
        gradButton(
            busy
                ? 'Preparando...'
                : (widget.owner
                    ? 'Adicionar pacote ao catalogo'
                    : 'Salvar pacote'),
            busy ? null : _save,
            icon: widget.owner ? Icons.publish : Icons.save_outlined),
        ]),
      ),
    );
  }
}

/// Painel do dono: pacotes normais e Premium, precos que ele
/// escolhe, liberacao por e-mail (sem anuncios ou pacote Premium)
/// e registro local de pedidos/liberacoes deste aparelho.
class OwnerPanel extends StatefulWidget {
  const OwnerPanel({super.key});
  @override
  State<OwnerPanel> createState() => _OwnerPanelState();
}

class _OwnerPanelState extends State<OwnerPanel> {
  List<StickerPack> myOwnerPacks = [];
  List<StickerPack> myPacks = [];
  List<Map<String, dynamic>> sales = [];
  final premiumEmail = TextEditingController();
  final adsPriceField = TextEditingController();
  final packPriceField = TextEditingController();
  String target = 'sem_anuncios';
  String? releaseCode;
  String? releaseInfo;

  @override
  void dispose() {
    premiumEmail.dispose();
    adsPriceField.dispose();
    packPriceField.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await LocalPacks.load(LocalPacks.ownerKey, owner: true);
    final mine = await LocalPacks.load(LocalPacks.mineKey, owner: false);
    final ads = await Premium.price();
    final pack = await Premium.packPrice();
    final log = await SalesLog.load();
    if (mounted) {
      setState(() {
        myOwnerPacks = list;
        myPacks = mine;
        sales = log;
        adsPriceField.text = ads.toStringAsFixed(2).replaceAll('.', ',');
        packPriceField.text = pack.toStringAsFixed(2).replaceAll('.', ',');
        if (target != 'sem_anuncios' &&
            !list.any((p) => p.id == target && p.premium)) {
          target = 'sem_anuncios';
        }
      });
    }
  }

  double? _parse(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _savePrices() async {
    final ads = _parse(adsPriceField);
    final pack = _parse(packPriceField);
    if (ads == null || ads <= 0 || pack == null || pack <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Coloca valores validos nos dois precos.')));
      return;
    }
    await Premium.setPrice(ads);
    await Premium.setPackPrice(pack);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Precos salvos neste aparelho. Pra valer pra todo mundo, entram na proxima versao do app.')));
    }
  }

  Future<void> _generate() async {
    final mail = premiumEmail.text.trim().toLowerCase();
    if (!mail.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Coloca o e-mail da conta da pessoa.')));
      return;
    }
    if (target == 'sem_anuncios') {
      final price = await Premium.price();
      await SalesLog.add(
          'sem_anuncios', mail, 'Premium sem anuncios', price, 'liberado');
      setState(() {
        releaseCode = Premium.codeFor(mail);
        releaseInfo = 'Sem anuncios pra $mail';
      });
    } else {
      final pack = myOwnerPacks.firstWhere((p) => p.id == target);
      final price = pack.price > 0 ? pack.price : await Premium.packPrice();
      await SalesLog.add('pacote_premium', mail, pack.name, price, 'liberado');
      setState(() {
        releaseCode = Premium.codeForPack(mail, pack.id);
        releaseInfo = 'Pacote "${pack.name}" pra $mail';
      });
    }
    _load();
  }

  Future<void> _editPackPremium(StickerPack pack) async {
    final priceField = TextEditingController(
        text: pack.price > 0
            ? pack.price.toStringAsFixed(2).replaceAll('.', ',')
            : '');
    var premium = pack.premium;
    final waNameField = TextEditingController(text: pack.waName);
    final waPublisherField = TextEditingController(text: pack.waPublisher);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: card2,
          title: Text(pack.name),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: waNameField,
              decoration: fieldDeco(
                  'Descricao no WhatsApp', Icons.chat_outlined),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: waPublisherField,
              decoration: fieldDeco(
                  'Autor/editora no WhatsApp', Icons.person_outline),
            ),
            const SizedBox(height: 6),
            const Text(
                'E isso que aparece na figurinha no WhatsApp. So voce edita.',
                style: TextStyle(color: Colors.white54, fontSize: 13)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Pacote Premium'),
              subtitle: const Text('Selo, previa e compra no Pix'),
              value: premium,
              activeColor: purple,
              onChanged: (v) => setLocal(() => premium = v),
            ),
            if (premium)
              TextField(
                controller: priceField,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: fieldDeco(
                    'Preco deste pacote (R\$) - vazio usa o geral',
                    Icons.payments_outlined),
              ),
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await LocalPacks.updatePremium(
          pack.id, premium, premium ? (_parse(priceField) ?? 0) : 0,
          whatsappName: waNameField.text,
          whatsappPublisher: waPublisherField.text);
      await _load();
    }
  }

  Widget _counterBox(String value, String label) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [blue, purple]),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(children: [
          Text(value,
              style: const TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w900)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      );

  String _when(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final premiumPacks = myOwnerPacks.where((p) => p.premium).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Painel do dono')),
      body: WispBackground(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Container(
            decoration: wispCard(radius: 24),
            padding: const EdgeInsets.all(18),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sectionTitle('Contador do app',
                      sub: 'So voce ve isso, aqui no painel do dono.',
                      icon: Icons.bar_chart_outlined),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(
                        child: _counterBox(
                            '${myOwnerPacks.fold<int>(0, (a, p) => a + p.count) + myPacks.fold<int>(0, (a, p) => a + p.count)}',
                            'figurinhas no app')),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _counterBox(
                            '${myOwnerPacks.length + myPacks.length}',
                            'pacotes no app')),
                  ]),
                  const SizedBox(height: 10),
                  Text(
                      'Seus pacotes do catalogo: ${myOwnerPacks.length} pacotes, ${myOwnerPacks.fold<int>(0, (a, p) => a + p.count)} figurinhas (${myOwnerPacks.where((p) => p.premium).length} Premium).',
                      style: const TextStyle(
                          color: Colors.white60, fontSize: 13, height: 1.35)),
                ]),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: wispCard(radius: 24),
            padding: const EdgeInsets.all(18),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sectionTitle('Ultimo compartilhar',
                      sub: 'Diagnostico do compartilhar pro app, so voce ve.',
                      icon: Icons.share_outlined),
                  const SizedBox(height: 10),
                  Text(
                      SharedInbox.lastDiag.isEmpty
                          ? 'Nenhum compartilhamento nesta abertura do app.'
                          : SharedInbox.lastDiag,
                      style: const TextStyle(
                          color: Colors.white60, fontSize: 12, height: 1.35)),
                ]),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: wispCard(radius: 24),
            padding: const EdgeInsets.all(18),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sectionTitle('Suas figurinhas, do seu jeito',
                      sub:
                          'Foto e gif do seu celular, com editor de forma, zoom, trecho e audio .opus. Cria pacote normal ou Premium, sem borda branca.',
                      icon: Icons.auto_awesome),
                  const SizedBox(height: 16),
                  gradButton('Adicionar pacote com minhas figurinhas',
                      () async {
                    final created = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                const PackBuilder(owner: true)));
                    if (created == true) _load();
                  }, icon: Icons.add_photo_alternate_outlined),
                ]),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: wispCard(radius: 24, premium: true),
            padding: const EdgeInsets.all(18),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sectionTitle('Seus precos',
                      sub:
                          'Voce escolhe quanto custa acabar com os anuncios e quanto custam as figurinhas Premium.',
                      icon: Icons.payments_outlined),
                  const SizedBox(height: 14),
                  TextField(
                    controller: adsPriceField,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    decoration: fieldDeco(
                        'Acabar com anuncios (R\$)', Icons.block_outlined),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: packPriceField,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    decoration: fieldDeco(
                        'Figurinhas Premium - preco geral (R\$)',
                        Icons.workspace_premium),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                      'Cada pacote Premium pode ter preco proprio na hora de criar ou tocando no selo dele aqui embaixo.',
                      style: TextStyle(color: Colors.white54, fontSize: 13)),
                  const SizedBox(height: 14),
                  gradButton('Salvar precos', _savePrices,
                      icon: Icons.save_outlined),
                ]),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: wispCard(radius: 24),
            padding: const EdgeInsets.all(18),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sectionTitle('Liberar pra quem pagou',
                      sub:
                          'A pessoa paga o Pix, te manda o e-mail da conta, voce escolhe o que liberar, gera o codigo e manda pra ela colar no app.',
                      icon: Icons.vpn_key_outlined),
                  const SizedBox(height: 14),
                  TextField(
                    controller: premiumEmail,
                    keyboardType: TextInputType.emailAddress,
                    decoration: fieldDeco(
                        'E-mail da conta de quem pagou', Icons.mail_outline),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: target,
                    dropdownColor: card2,
                    decoration:
                        fieldDeco('O que liberar', Icons.lock_open_outlined),
                    items: [
                      const DropdownMenuItem(
                          value: 'sem_anuncios',
                          child: Text('Premium sem anuncios')),
                      ...premiumPacks.map((p) => DropdownMenuItem(
                          value: p.id,
                          child: Text('Pacote Premium: ${p.name}'))),
                    ],
                    onChanged: (v) =>
                        setState(() => target = v ?? 'sem_anuncios'),
                  ),
                  if (premiumPacks.isEmpty) ...[
                    const SizedBox(height: 8),
                    const Text(
                        'Nenhum pacote Premium ainda. Cria um pacote Premium pra ele aparecer aqui.',
                        style: TextStyle(color: Colors.white54, fontSize: 13)),
                  ],
                  const SizedBox(height: 14),
                  gradButton('Gerar codigo de liberacao', _generate,
                      icon: Icons.vpn_key_outlined, goldButton: true),
                  if (releaseCode != null) ...[
                    const SizedBox(height: 14),
                    Text(releaseInfo ?? '',
                        style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: SelectableText(releaseCode!,
                            style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: releaseCode!));
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Codigo copiado. Manda pra pessoa.')));
                          }
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('Copiar'),
                      ),
                    ]),
                  ],
                ]),
          ),
          const SizedBox(height: 22),
          sectionTitle('Pacotes que voce adicionou',
              icon: Icons.collections_bookmark_outlined),
          const SizedBox(height: 10),
          if (myOwnerPacks.isEmpty)
            const Text(
                'Nenhum ainda. O primeiro que voce adicionar aparece aqui e no catalogo.',
                style: TextStyle(color: Colors.white54)),
          ...myOwnerPacks.map((pack) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  decoration: wispCard(radius: 18, premium: pack.premium),
                  child: ListTile(
                    leading: SizedBox(
                      width: 54,
                      height: 54,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: _stickerImage(pack, 0),
                      ),
                    ),
                    title: Row(children: [
                      Flexible(
                          child: Text(pack.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800))),
                      if (pack.premium) ...[
                        const SizedBox(width: 8),
                        premiumBadge(),
                      ],
                    ]),
                    subtitle: Text(
                        '${pack.category} - ${pack.count} figurinhas${pack.animated ? ' animadas' : ''}${pack.hasSound ? ' - com som' : ''}\nNo WhatsApp: ${pack.waName} - ${pack.waPublisher}'
                        '${pack.premium ? ' - ${pack.price > 0 ? money(pack.price) : 'preco geral'}' : ''}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        icon: Icon(Icons.workspace_premium,
                            color: pack.premium ? gold : Colors.white38),
                        tooltip: 'Descricao no WhatsApp, Premium e preco',
                        onPressed: () => _editPackPremium(pack),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.redAccent),
                        tooltip: 'Apagar pacote',
                        onPressed: () async {
                          if (!await confirmDeletePack(context, pack) ||
                              !mounted) {
                            return;
                          }
                          await LocalPacks.remove(
                              LocalPacks.ownerKey, pack.id);
                          await _load();
                        },
                      ),
                    ]),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => PackPage(pack: pack))),
                  ),
                ),
              )),
          const SizedBox(height: 14),
          sectionTitle('Pedidos e liberacoes',
              sub:
                  'Registro deste aparelho: quem voce liberou aqui, o que foi e por quanto. Sem servidor, pedido de outro celular nao chega sozinho aqui; a pessoa te chama com o comprovante e o e-mail.',
              icon: Icons.receipt_long_outlined),
          const SizedBox(height: 10),
          if (sales.isEmpty)
            const Text('Nada ainda. Quando voce liberar alguem, aparece aqui.',
                style: TextStyle(color: Colors.white54)),
          ...sales.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  decoration: wispCard(radius: 16),
                  child: ListTile(
                    leading: Icon(
                        e['type'] == 'sem_anuncios'
                            ? Icons.block_outlined
                            : Icons.workspace_premium,
                        color: gold),
                    title: Text(
                        '${e['item']} - ${money((e['price'] as num?)?.toDouble() ?? 0)}',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(
                        '${e['email']} - ${e['status']} - ${_when((e['at'] as num?)?.toInt() ?? 0)}'),
                  ),
                ),
              )),
          const SizedBox(height: 20),
        ]),
      ),
    );
  }
}

/// Configuracoes: Premium sem anuncios com Pix copia e cola,
/// igual ao WisPainel, e codigo de liberacao do dono.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final code = TextEditingController();
  String email = '';
  bool premium = false;
  double price = WispConfig.premiumPrice;
  String? msg;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    email = await LocalAccount.currentEmail();
    premium = await Premium.isPremium(email);
    price = await Premium.price();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configuracoes')),
      body: WispBackground(
        child: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          decoration: wispCard(radius: 24, premium: premium),
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(premium ? Icons.workspace_premium : Icons.star_outline,
                  color: purple),
              const SizedBox(width: 8),
              const Text('Premium sem anuncios',
                  style:
                      TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
            ]),
            const SizedBox(height: 8),
            if (premium)
              const Text(
                  'Voce ja e Premium neste aparelho. Nenhum anuncio aparece pra voce.',
                  style: TextStyle(color: Colors.white70))
            else ...[
              Text(
                  'Paga uma vez no Pix e some o anuncio do app. Depois do pagamento, pede seu codigo de liberacao pro Benny e cola aqui embaixo.',
                  style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              PixBox(amount: price, title: 'Pagar com Pix'),
              const SizedBox(height: 20),
              TextField(
                controller: code,
                textCapitalization: TextCapitalization.characters,
                decoration: fieldDeco(
                    'Codigo de liberacao (WISP-XXXX-XXXX)',
                    Icons.vpn_key_outlined),
              ),
              if (msg != null) ...[
                const SizedBox(height: 10),
                Text(msg!,
                    style: const TextStyle(color: Colors.orangeAccent)),
              ],
              const SizedBox(height: 14),
              gradButton('Liberar Premium', () async {
                final ok = await Premium.redeem(email, code.text);
                if (ok) {
                  await SalesLog.add('sem_anuncios', email,
                      'Premium sem anuncios', price, 'liberado');
                }
                setState(() {
                  premium = ok || premium;
                  msg = ok
                      ? null
                      : 'Codigo nao confere com o e-mail desta conta. Confere e tenta de novo.';
                });
                if (ok && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Premium liberado. Sem anuncios!')));
                }
              }, icon: Icons.workspace_premium),
            ],
          ]),
        ),
        const SizedBox(height: 16),
        Text('Conta: $email',
            style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 6),
        const Text('WispSticker ${WispConfig.version} - Feito por Benny',
            style: TextStyle(color: Colors.white38)),
        ]),
      ),
    );
  }
}
