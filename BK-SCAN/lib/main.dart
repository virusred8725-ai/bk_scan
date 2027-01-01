import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const bleu = Color(0xFF0052E0);
const bleuFonce = Color(0xFF003CC0);
const encre = Color(0xFF131A30);
const gris = Color(0xFF4A5573);

// ===== TES INFORMATIONS : modifie seulement ces lignes =====
const monNom = 'BLOUKOUTOU Koffi Emmanuel';
const maPhrase =
    'Développeur d’applications et actuellement élève-professeur à l’ENS d’Atakpamé (2025-2028)';
const monEmail = 'virusred8725@gmail.com';
const monWhatsApp = '22892943292'; // 228 + numéro, sans + ni espaces
// ===========================================================

final modeSombre = ValueNotifier<bool>(false);

void main() => runApp(
  ValueListenableBuilder<bool>(
    valueListenable: modeSombre,
    builder: (context, sombre, _) => MaterialApp(
      title: 'BKscan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: bleu),
        scaffoldBackgroundColor: const Color(0xFFF8F9FD),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: bleu,
          brightness: Brightness.dark,
        ),
      ),
      themeMode: sombre ? ThemeMode.dark : ThemeMode.light,
      home: const Accueil(),
    ),
  ),
);

class Accueil extends StatefulWidget {
  const Accueil({super.key});

  @override
  State<Accueil> createState() => _AccueilState();
}

class _AccueilState extends State<Accueil> {
  List<File> documents = [];
  int onglet = 0;
  bool nomAvecDate = false;

  @override
  void initState() {
    super.initState();
    chargerReglages();
    charger();
  }

  // ---------- Réglages ----------

  Future<File> fichierReglages() async {
    final base = await getApplicationDocumentsDirectory();
    return File('${base.path}/reglages.json');
  }

  Future<void> chargerReglages() async {
    try {
      final f = await fichierReglages();
      if (!await f.exists()) return;
      final r = jsonDecode(await f.readAsString());
      modeSombre.value = r['sombre'] == true;
      if (mounted) setState(() => nomAvecDate = r['date'] == true);
    } catch (_) {
      // Réglages illisibles : on garde les valeurs par défaut
    }
  }

  Future<void> sauverReglages() async {
    final f = await fichierReglages();
    await f.writeAsString(
      jsonEncode({'sombre': modeSombre.value, 'date': nomAvecDate}),
    );
  }

  String nomPropose() {
    if (!nomAvecDate) return 'Scan ${documents.length + 1}';
    final d = DateTime.now();
    String deux(int n) => n.toString().padLeft(2, '0');
    return 'Scan ${deux(d.day)}-${deux(d.month)}-${d.year}';
  }

  // ---------- Fichiers ----------

  Future<Directory> dossier() async {
    final base = await getApplicationDocumentsDirectory();
    return Directory('${base.path}/scans').create(recursive: true);
  }

  Future<void> charger() async {
    final d = await dossier();
    final liste =
        d
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.pdf'))
            .toList()
          ..sort(
            (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
          );
    if (mounted) setState(() => documents = liste);
  }

  String nomDe(File f) =>
      f.uri.pathSegments.last.replaceAll(RegExp(r'\.pdf$'), '');

  void message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  Future<String?> demanderNom(String propose) {
    var nom = propose;
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Nom du document'),
        content: TextFormField(
          initialValue: propose,
          autofocus: true,
          maxLength: 60,
          onChanged: (v) => nom = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, nom),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  Future<void> scanner() async {
    try {
      final resultat = await CunningDocumentScanner.getPictures(
        noOfPages: 20,
        asPdf: true,
      );
      if (!mounted || resultat == null || resultat.isEmpty) return;

      final propose = nomPropose();
      var nom = await demanderNom(propose);
      if (nom == null) return;
      nom = nom.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
      if (nom.isEmpty) nom = propose;

      final d = await dossier();
      var fichier = File('${d.path}/$nom.pdf');
      var i = 2;
      while (fichier.existsSync()) {
        fichier = File('${d.path}/$nom ($i).pdf');
        i++;
      }
      await File(resultat.first).copy(fichier.path);
      await charger();
      if (mounted) setState(() => onglet = 1);
    } catch (e) {
      message('Erreur : $e');
    }
  }

  Future<void> ouvrir(File f) async {
    final r = await OpenFilex.open(f.path);
    if (r.type != ResultType.done) message('Impossible d’ouvrir le PDF');
  }

  Future<void> partager(File f) async {
    await Share.shareXFiles([XFile(f.path)]);
  }

  Future<void> choisirEtPartager() async {
    if (documents.isEmpty) {
      message('Scanne d’abord un document');
      return;
    }
    final choix = await showModalBottomSheet<File>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Quel PDF veux-tu partager ?')),
            for (final f in documents)
              ListTile(
                leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
                title: Text(nomDe(f)),
                onTap: () => Navigator.pop(c, f),
              ),
          ],
        ),
      ),
    );
    if (choix != null) await partager(choix);
  }

  Future<void> supprimer(File f) async {
    final oui = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Supprimer « ${nomDe(f)} » ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Non'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Oui'),
          ),
        ],
      ),
    );
    if (oui != true) return;
    await f.delete();
    await charger();
  }

  void aPropos() {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/photo.jpg',
                  width: 100,
                  height: 100,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.account_circle, size: 100, color: bleu),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                monNom,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const Text(maPhrase, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              const SelectableText(monEmail),
              const SelectableText('+$monWhatsApp'),
              const SizedBox(height: 12),
              const Text('BKscan 1.3.0'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Future<void> contacterWhatsApp() async {
    try {
      final ok = await launchUrl(
        Uri.parse('https://wa.me/$monWhatsApp'),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) message('Impossible d’ouvrir WhatsApp');
    } catch (e) {
      message('Erreur : $e');
    }
  }

  Future<void> toutSupprimer() async {
    if (documents.isEmpty) {
      message('Aucun document à supprimer');
      return;
    }
    final oui = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer tous les PDF ?'),
        content: Text(
          '${documents.length} document(s) seront supprimés définitivement.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Tout supprimer'),
          ),
        ],
      ),
    );
    if (oui != true) return;
    for (final f in documents) {
      await f.delete();
    }
    await charger();
  }

  // ---------- Écrans ----------

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            entete(),
            Expanded(
              child: [pageAccueil, pageDocuments, pageParametres][onglet](),
            ),
          ],
        ),
        bottomNavigationBar: barre(),
      ),
    );
  }

  Widget entete() {
    final haut = MediaQuery.of(context).padding.top;
    return ClipPath(
      clipper: Vague(),
      child: Container(
        height: haut + 88,
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(20, haut + 8, 8, 0),
        alignment: Alignment.topLeft,
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [bleuFonce, bleu]),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'BKscan',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            PopupMenuButton<String>(
              iconColor: Colors.white,
              onSelected: (_) => aPropos(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'apropos', child: Text('À propos')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget pageAccueil() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: Column(
        children: [
          logo(),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w900),
              children: [
                const TextSpan(
                  text: 'BK',
                  style: TextStyle(color: bleu),
                ),
                TextSpan(
                  text: 'scan',
                  style: TextStyle(
                    color: modeSombre.value ? Colors.white : encre,
                  ),
                ),
              ],
            ),
          ),
          Text(
            'Scannez  •  Gérez  •  Partagez',
            style: TextStyle(
              fontSize: 17,
              color: modeSombre.value ? Colors.white70 : gris,
            ),
          ),
          const SizedBox(height: 24),
          carte(
            couleurs: const [Color(0xFF0E8F3A), Color(0xFF2FC24E)],
            icone: Icons.crop_free,
            titre: 'Scanner',
            texte: 'Numériser un document',
            action: scanner,
          ),
          carte(
            couleurs: const [Color(0xFF0046D5), Color(0xFF0A6BFF)],
            icone: Icons.description,
            titre: 'Liste des PDF',
            texte: 'Voir vos fichiers',
            action: () => setState(() => onglet = 1),
          ),
          carte(
            couleurs: const [Color(0xFFD00A12), Color(0xFFFF3B40)],
            icone: Icons.share,
            titre: 'Partager',
            texte: 'Partager un PDF',
            action: choisirEtPartager,
          ),
          const Row(
            children: [
              Expanded(child: Divider()),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Icon(Icons.folder_open, color: bleu, size: 32),
              ),
              Expanded(child: Divider()),
            ],
          ),
          Text(
            'Votre scanner PDF simple et efficace',
            style: TextStyle(
              color: modeSombre.value ? Colors.white70 : gris,
              fontSize: 15,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  Widget logo() {
    return SizedBox(
      width: 120,
      height: 110,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(child: CustomPaint(painter: Coins())),
          const Icon(Icons.description_outlined, color: bleu, size: 80),
          Positioned(
            right: 8,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFD50A14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'PDF',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget carte({
    required List<Color> couleurs,
    required IconData icone,
    required String titre,
    required String texte,
    required VoidCallback action,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        elevation: 5,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          height: 96,
          decoration: BoxDecoration(gradient: LinearGradient(colors: couleurs)),
          child: InkWell(
            onTap: action,
            child: Row(
              children: [
                SizedBox(
                  width: 100,
                  child: Icon(icone, color: Colors.white, size: 52),
                ),
                Container(width: 1.5, height: 66, color: Colors.white70),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        texte,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 36,
                  height: 36,
                  margin: const EdgeInsets.only(right: 16),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white),
                  ),
                  child: const Icon(Icons.chevron_right, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget pageDocuments() {
    if (documents.isEmpty) {
      return const Center(child: Text('Aucun document'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: documents.length,
      itemBuilder: (context, i) {
        final f = documents[i];
        return Card(
          child: ListTile(
            leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
            title: Text(nomDe(f)),
            onTap: () => ouvrir(f),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.share),
                  onPressed: () => partager(f),
                ),
                IconButton(
                  icon: const Icon(Icons.delete),
                  onPressed: () => supprimer(f),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget pageParametres() {
    return ListView(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.dark_mode),
          title: const Text('Mode sombre'),
          value: modeSombre.value,
          onChanged: (v) {
            setState(() => modeSombre.value = v);
            sauverReglages();
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.calendar_today),
          title: const Text('Nom automatique avec la date'),
          value: nomAvecDate,
          onChanged: (v) {
            setState(() => nomAvecDate = v);
            sauverReglages();
          },
        ),
        ListTile(
          leading: const Icon(Icons.delete_forever, color: Colors.red),
          title: const Text('Supprimer tous les PDF'),
          subtitle: Text('${documents.length} document(s)'),
          onTap: toutSupprimer,
        ),
        ListTile(
          leading: const Icon(Icons.chat, color: Colors.green),
          title: const Text('Me contacter sur WhatsApp'),
          onTap: contacterWhatsApp,
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('À propos'),
          onTap: aPropos,
        ),
      ],
    );
  }

  Widget barre() {
    const elements = [
      (Icons.home, 'Accueil'),
      (Icons.folder, 'Mes PDF'),
      (Icons.settings, 'Paramètres'),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Material(
          color: modeSombre.value ? const Color(0xFF1E2235) : Colors.white,
          elevation: 6,
          borderRadius: BorderRadius.circular(32),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              for (var i = 0; i < elements.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => onglet = i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            elements[i].$1,
                            color: onglet == i ? bleu : Colors.grey,
                          ),
                          Text(
                            elements[i].$2,
                            style: TextStyle(
                              color: onglet == i ? bleu : Colors.grey,
                              fontWeight: onglet == i
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          Container(
                            margin: const EdgeInsets.only(top: 3),
                            height: 3,
                            width: 56,
                            color: onglet == i ? bleu : Colors.transparent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// La vague bleue en haut
class Vague extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height - 20)
    ..quadraticBezierTo(
      s.width * 0.22,
      s.height + 14,
      s.width * 0.55,
      s.height - 18,
    )
    ..quadraticBezierTo(s.width * 0.82, s.height - 40, s.width, s.height - 24)
    ..lineTo(s.width, 0)
    ..close();

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

// Les quatre coins autour du logo
class Coins extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final trait = Paint()
      ..color = bleu
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    const l = 22.0;
    final w = s.width, h = s.height;
    canvas.drawPath(
      Path()
        ..moveTo(3, l)
        ..lineTo(3, 3)
        ..lineTo(l, 3)
        ..moveTo(w - l, 3)
        ..lineTo(w - 3, 3)
        ..lineTo(w - 3, l)
        ..moveTo(w - 3, h - l)
        ..lineTo(w - 3, h - 3)
        ..lineTo(w - l, h - 3)
        ..moveTo(l, h - 3)
        ..lineTo(3, h - 3)
        ..lineTo(3, h - l),
      trait,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
