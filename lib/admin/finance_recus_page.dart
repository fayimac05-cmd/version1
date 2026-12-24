// lib/admin/finance_recus_page.dart
// Reçus & Rapports (d'après la maquette) : aperçu d'un reçu, filtres de recherche,
// rapports disponibles (PDF / Excel) et derniers reçus émis.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';
import '../widgets/scolarhub_logo.dart';

class FinanceRecusPage extends StatefulWidget {
  final String? annee;
  const FinanceRecusPage({super.key, required this.annee});
  @override
  State<FinanceRecusPage> createState() => _FinanceRecusPageState();
}

class _FinanceRecusPageState extends State<FinanceRecusPage> {
  Map<String, dynamic> _resume = {};
  List<Map<String, dynamic>> _recus = [];
  bool _charge = true;
  String? _erreur;

  // Filtres
  late DateTimeRange _periode;
  final _q = TextEditingController();
  String _type = 'tous'; // tous | inscription | scolarite
  String _statut = 'valide'; // tous | valide | annule

  // Aperçu
  Map<String, dynamic>? _selection;
  Map<String, dynamic>? _recuApercu;
  bool _chargeApercu = false;
  bool _toutVoir = false;
  final _cleRapports = GlobalKey();
  final _defil = ScrollController();

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    final m = RegExp(r'(\d{4})').firstMatch(widget.annee ?? '');
    final debut = m != null ? DateTime(int.parse(m.group(1)!), 9, 1) : DateTime(n.month >= 9 ? n.year : n.year - 1, 9, 1);
    _periode = DateTimeRange(start: debut.isAfter(n) ? n : debut, end: n);
    _recharger();
  }

  @override
  void dispose() {
    _q.dispose();
    _defil.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _liste(dynamic v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _recharger() async {
    final res = await Future.wait([
      FinanceService.versements(du: dateIso(_periode.start), au: dateIso(_periode.end), q: _q.text.trim(), statut: _statut == 'tous' ? 'tous' : (_statut == 'annule' ? 'annule' : null)),
      FinanceService.recusResume(),
    ]);
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (res[0]['success'] == true) {
        var l = _liste(res[0]['data']);
        if (_type != 'tous') l = l.where((v) => _typeFrais(v) == (_type == 'inscription' ? 'Inscription' : 'Scolarité')).toList();
        _recus = l;
        _erreur = null;
      } else {
        _erreur = '${res[0]['message']}';
      }
      if (res[1]['success'] == true) _resume = res[1];
    });
    final premier = _recus.where((v) => v['statut'] == 'reussi').toList();
    if (_selection == null && premier.isNotEmpty) _choisir(premier.first, defiler: false);
  }

  Future<void> _chargerResume() async {
    final r = await FinanceService.recusResume();
    if (mounted && r['success'] == true) setState(() => _resume = r);
  }

  String _typeFrais(Map<String, dynamic> v) => finNum(v['rang']) <= 1 ? 'Inscription' : 'Scolarité';

  String _jour(dynamic iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    String d2(int n) => n.toString().padLeft(2, '0');
    return '${d2(d.day)}/${d2(d.month)}/${d.year}';
  }

  String _jourHeure(dynamic iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    String d2(int n) => n.toString().padLeft(2, '0');
    return '${d2(d.day)}/${d2(d.month)}/${d.year} à ${d2(d.hour)}:${d2(d.minute)}';
  }

  Future<void> _choisirPeriode() async {
    final r = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)), initialDateRange: _periode);
    if (r != null) setState(() => _periode = r);
  }

  Future<void> _choisir(Map<String, dynamic> v, {bool defiler = true}) async {
    if (v['statut'] != 'reussi') {
      finMessage(context, "Ce versement est annulé : il n'a pas de reçu valide.", erreur: true);
      return;
    }
    setState(() {
      _selection = v;
      _chargeApercu = true;
    });
    if (defiler && _defil.hasClients) _defil.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
    final r = await FinanceService.recu(v['id'], apercu: true);
    if (!mounted) return;
    setState(() {
      _chargeApercu = false;
      _recuApercu = r['success'] == true ? Map<String, dynamic>.from(r['recu'] as Map) : null;
    });
  }

  Future<void> _noter(String type, String nom) async {
    await FinanceService.noterRapport(type, nom);
    _chargerResume();
  }

  void _versLesRapports() {
    final c = _cleRapports.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  // ── Génération des rapports ─────────────────────────────────
  Future<void> _pdf(String nom, String sous, List<(String, List<String>, List<List<String>>)> sections) async {
    final doc = pw.Document();
    pw.Widget cell(String t, {bool gras = false}) => pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: pw.Text(finL1(t), style: pw.TextStyle(fontSize: 8, fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal)),
        );
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (c) => [
        pw.Text(finL1(nom), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.Text(finL1(sous), style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        for (final s in sections) ...[
          pw.SizedBox(height: 12),
          if (s.$1.isNotEmpty) pw.Text(finL1(s.$1), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          if (s.$1.isNotEmpty) pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(width: 0.4, color: PdfColors.grey500),
            children: [
              pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey300), children: [for (final t in s.$2) cell(t, gras: true)]),
              for (final l in s.$3) pw.TableRow(children: [for (final t in l) cell(t)]),
            ],
          ),
        ],
      ],
    ));
    final d = DateTime.now();
    String d2(int n) => n.toString().padLeft(2, '0');
    final fichier = '${finL1(nom).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_${d.year}-${d2(d.month)}-${d2(d.day)}.pdf';
    final octets = await doc.save();
    if (!mounted) return;
    final choix = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(nom),
        content: const Text('Que voulez-vous faire avec ce document ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          OutlinedButton.icon(onPressed: () => Navigator.pop(ctx, 'pdf'), icon: const Icon(Icons.download_rounded, size: 18), label: const Text('Télécharger PDF')),
          FilledButton.icon(onPressed: () => Navigator.pop(ctx, 'imprimer'), icon: const Icon(Icons.print_rounded, size: 18), label: const Text('Imprimer')),
        ],
      ),
    );
    if (choix != null) await _noter('rapport', nom);
    if (choix == 'pdf') {
      await Printing.sharePdf(bytes: octets, filename: fichier);
    } else if (choix == 'imprimer') {
      await Printing.layoutPdf(onLayout: (_) async => octets, name: fichier);
    }
  }

  String _n(dynamic v) => fcfa(v, unite: false);
  String get _sousTitre => 'Année ${widget.annee ?? ''}';

  Future<void> _listeRecus() async {
    final l = _recus.where((v) => v['statut'] == 'reussi').toList();
    final total = l.fold<num>(0, (s, v) => s + finNum(v['montant']));
    await _pdf('Liste des recus', '$_sousTitre  -  ${l.length} recus  -  Total ${fcfa(total)}', [
      ('', ['Recu', 'Date', 'Etudiant', 'Matricule', 'Type', 'Montant', 'Moyen'], [
        for (final v in l) ['${v['numero_recu'] ?? ''}', _jour(v['date']), '${v['nom'] ?? ''} ${v['prenoms'] ?? ''}', '${v['matricule'] ?? ''}', _typeFrais(v), _n(v['montant']), kModes['${v['mode']}'] ?? '${v['mode']}'],
      ]),
    ]);
  }

  Future<void> _exportExcel() async {
    String c(dynamic v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
    final b = StringBuffer('Recu;Date;Matricule;Nom;Prenoms;Filiere;Type;Montant;Moyen;Reference;Statut\n');
    for (final v in _recus) {
      b.writeln([c(v['numero_recu']), _jour(v['date']), c(v['matricule']), c(v['nom']), c(v['prenoms']), c(v['filiere_nom']), _typeFrais(v), finNum(v['montant']).round(), c(kModes['${v['mode']}'] ?? v['mode']), c(v['reference']), v['statut'] == 'reussi' ? 'Valide' : 'Annule'].join(';'));
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    await _noter('export', 'Export Excel encaissements');
    if (mounted) finMessage(context, 'Encaissements copiés : colle-les dans Excel (Ctrl+V).');
  }

  Future<void> _bilan() async {
    final r = await FinanceService.rapport(widget.annee);
    if (!mounted) return;
    if (r['success'] != true) {
      finMessage(context, '${r['message']}', erreur: true);
      return;
    }
    final k = Map<String, dynamic>.from(r['kpis'] as Map);
    await _pdf('Bilan financier annuel', _sousTitre, [
      ('Synthese', ['Indicateur', 'Valeur (FCFA)'], [
        ['Montant attendu', _n(k['attendu'])],
        ['Montant encaisse (scolarite)', _n(k['encaisse'])],
        ['Reste a recouvrer', _n(k['reste'])],
        ['Taux de recouvrement', '${k['taux']} %'],
        ['Recettes de l\'annee', _n(r['recettes'])],
        ['Depenses de l\'annee', _n(r['depenses'])],
        ['Solde', _n(r['solde'])],
      ]),
      ('Par mois', ['Mois', 'Recettes', 'Depenses'], [
        for (final m in _liste(r['mensuel'])) ['${m['mois']}', _n(m['recettes']), _n(m['depenses'])],
      ]),
      ('Recettes par mode de paiement', ['Mode', 'Nombre', 'Total'], [
        for (final m in _liste(r['par_mode'])) ['${m['label']}', '${m['nombre']}', _n(m['total'])],
      ]),
    ]);
  }

  Future<void> _impayes() async {
    final r = await FinanceService.etudiants(annee: widget.annee);
    if (!mounted) return;
    if (r['success'] != true) {
      finMessage(context, '${r['message']}', erreur: true);
      return;
    }
    final l = _liste(r['data']).where((e) => finNum(e['reste']) > 0).toList()..sort((a, b) => finNum(b['montant_en_retard']).compareTo(finNum(a['montant_en_retard'])));
    final total = l.fold<num>(0, (s, e) => s + finNum(e['reste']));
    await _pdf('Rapport des impayes', '$_sousTitre  -  ${l.length} etudiants  -  Reste a recouvrer ${fcfa(total)}', [
      ('', ['Matricule', 'Etudiant', 'Filiere / niveau', 'Total du', 'Paye', 'Reste', 'En retard'], [
        for (final e in l) ['${e['matricule'] ?? ''}', '${e['nom'] ?? ''} ${e['prenoms'] ?? ''}', '${e['filiere_nom'] ?? ''} / ${e['niveau'] ?? ''}', _n(e['total_du']), _n(e['paye']), _n(e['reste']), _n(e['montant_en_retard'])],
      ]),
    ]);
  }

  Future<void> _parFiliere() async {
    final r = await FinanceService.etudiants(annee: widget.annee);
    if (!mounted) return;
    if (r['success'] != true) {
      finMessage(context, '${r['message']}', erreur: true);
      return;
    }
    final g = <String, List<Map<String, dynamic>>>{};
    for (final e in _liste(r['data'])) {
      g.putIfAbsent('${e['filiere_nom'] ?? '—'} / ${e['niveau'] ?? ''}', () => []).add(e);
    }
    final cles = g.keys.toList()..sort();
    await _pdf('Rapport par filiere', _sousTitre, [
      ('', ['Filiere / niveau', 'Etudiants', 'Attendu', 'Encaisse', 'Reste', 'Taux'], [
        for (final k in cles)
          () {
            final a = g[k]!.fold<num>(0, (s, e) => s + finNum(e['total_du']));
            final p = g[k]!.fold<num>(0, (s, e) => s + finNum(e['paye']));
            return [k, '${g[k]!.length}', _n(a), _n(p), _n(a - p), a > 0 ? '${(p / a * 100).round()} %' : '-'];
          }(),
      ]),
    ]);
  }

  Future<void> _rapportDepenses() async {
    final r = await FinanceService.depenses(widget.annee);
    if (!mounted) return;
    if (r['success'] != true) {
      finMessage(context, '${r['message']}', erreur: true);
      return;
    }
    final l = _liste(r['data']);
    final cat = <String, num>{};
    for (final d in l) {
      cat['${d['categorie']}'] = (cat['${d['categorie']}'] ?? 0) + finNum(d['montant']);
    }
    await _pdf('Rapport des depenses', '$_sousTitre  -  ${l.length} operations  -  Total ${fcfa(r['total'])}', [
      ('Par categorie', ['Categorie', 'Total'], [for (final e in cat.entries) [e.key, _n(e.value)]]),
      ('Detail', ['Date', 'Categorie', 'Libelle', 'Montant'], [for (final d in l) [_jour(d['date_depense']), '${d['categorie']}', '${d['libelle']}', _n(d['montant'])]]),
    ]);
  }

  // ═══ Interface ═══════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    if (_charge) return const Center(child: CircularProgressIndicator());
    if (_erreur != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_erreur!, style: const TextStyle(color: finRouge)),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: () {
                setState(() => _charge = true);
                _recharger();
              },
              child: const Text('Réessayer')),
        ]),
      );
    }
    return Container(
      color: fkFond,
      child: LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 1000;
        final apercu = _panneauApercu();
        final droite = Column(children: [_panneauFiltres(), const SizedBox(height: 14), _panneauRapports()]);
        return RefreshIndicator(
          onRefresh: _recharger,
          child: ListView(controller: _defil, padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
            FkEntete(
              icone: Icons.description_rounded,
              titre: 'Reçus & Rapports',
              sousTitre: 'Consultez, imprimez et exportez vos reçus et rapports financiers. Année ${widget.annee ?? ''}.',
              libelleBouton: 'Nouveau rapport',
              iconeBouton: Icons.bar_chart_rounded,
              onBouton: _versLesRapports,
            ),
            const SizedBox(height: 16),
            _kpis(),
            const SizedBox(height: 16),
            if (large)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 5, child: apercu), const SizedBox(width: 16), Expanded(flex: 5, child: droite)])
            else ...[apercu, const SizedBox(height: 14), droite],
            const SizedBox(height: 16),
            _panneauDerniers(),
          ]),
        );
      }),
    );
  }

  Widget _kpis() {
    return FkRangeeKpi(cartes: [
      FkKpi(icone: Icons.description_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: 'Reçus émis (total)', valeur: '${_resume['nb_recus'] ?? 0}', note: 'Montant total : ${fcfa(_resume['montant_recus'] ?? 0)}'),
      FkKpi(icone: Icons.check_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Recettes (année)', valeur: fcfa(_resume['recettes_annee'] ?? 0), note: 'Paiements et autres recettes'),
      FkKpi(icone: Icons.pie_chart_rounded, couleur: finRouge, fond: const Color(0xFFFFE4E4), titre: 'Rapports générés', valeur: '${_resume['rapports_mois'] ?? 0}', note: 'Ce mois'),
      FkKpi(icone: Icons.download_rounded, couleur: const Color(0xFF6D4AFF), fond: const Color(0xFFEDE6FF), titre: 'Exports effectués', valeur: '${_resume['exports'] ?? 0}', note: '(Excel)'),
    ]);
  }

  // ── Aperçu d'un reçu ────────────────────────────────────────
  Widget _panneauApercu() {
    return FkPanneau(
      titre: "Aperçu d'un reçu",
      icone: Icons.receipt_long_rounded,
      action: FilledButton.icon(
        onPressed: _selection == null ? null : () => ouvrirRecu(context, _selection!['id']),
        icon: const Icon(Icons.print_rounded, size: 16),
        label: const Text('Imprimer'),
        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: fkMarine, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
      ),
      child: _chargeApercu
          ? const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          : (_recuApercu == null || _selection == null
              ? const Padding(padding: EdgeInsets.all(24), child: Text('Choisis un reçu dans la liste pour le voir ici.', style: TextStyle(color: finGris)))
              : _recu()),
    );
  }

  Widget _recu() {
    final r = _recuApercu!;
    final etab = Map<String, dynamic>.from((r['etablissement'] ?? {}) as Map);
    final etu = Map<String, dynamic>.from((r['etudiant'] ?? {}) as Map);
    final type = _typeFrais(_selection!);
    final designation = type == 'Inscription' ? "Frais d'inscription" : 'Scolarité ${etu['niveau'] ?? ''}'.trim();
    Widget kv(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text.rich(TextSpan(children: [TextSpan(text: '$k : ', style: const TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: v)]), style: const TextStyle(fontSize: 12.5, color: finTexte)),
        );
    Widget ligne(String a, String b, {bool gras = false, Color? fond}) => Container(
          color: fond,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            Expanded(child: Text(a, style: TextStyle(fontSize: 12.5, fontWeight: gras ? FontWeight.w800 : FontWeight.w500))),
            Text(b, style: TextStyle(fontSize: 12.5, fontWeight: gras ? FontWeight.w800 : FontWeight.w500)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF94A3B8))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          const ScolarHubLogo(size: 40, surFondSombre: false),
          const SizedBox(width: 10),
          Expanded(child: Text('${etab['nom'] ?? ''}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
        ]),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          color: fkMarine,
          child: const Center(child: Text('REÇU DE PAIEMENT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16))),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, b) {
          final gauche = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            kv('Reçu N°', '${r['numero']}'),
            kv('Date', _jourHeure(r['date'])),
            kv('Étudiant', '${etu['prenoms'] ?? ''} ${etu['nom'] ?? ''}'),
            kv('Matricule', '${etu['matricule'] ?? ''}'),
          ]);
          final droite = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            kv('Filière', '${etu['filiere'] ?? ''}'),
            kv('Niveau', '${etu['niveau'] ?? ''}'),
            kv('Type de frais', type),
            kv('Année', '${r['annee_academique'] ?? ''}'),
          ]);
          if (b.maxWidth < 420) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [gauche, droite]);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: gauche), const SizedBox(width: 10), Expanded(child: droite)]);
        }),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(border: Border.all(color: fkMarine)),
          child: Column(children: [
            ligne('Désignation', 'Montant (FCFA)', gras: true, fond: const Color(0xFFE3EEFF)),
            ligne(designation, fcfa(r['montant'], unite: false)),
            ligne('Total payé', fcfa(r['montant'], unite: false), gras: true, fond: const Color(0xFFE3EEFF)),
            ligne('Total à payer (année)', fcfa(r['net_a_payer'], unite: false)),
            ligne('Total versé à ce jour', fcfa(r['total_paye'], unite: false)),
            ligne('Reste à payer', fcfa(r['reste'], unite: false), gras: true, fond: const Color(0xFFFFF3D6)),
          ]),
        ),
        const SizedBox(height: 10),
        kv('Moyen de paiement', '${r['mode'] ?? ''}'),
        if ('${r['reference'] ?? ''}'.isNotEmpty) kv('Référence', '${r['reference']}'),
        if ('${r['montant_lettres'] ?? ''}'.isNotEmpty) kv('Arrêté à la somme de', '${r['montant_lettres']}'),
        const SizedBox(height: 10),
        const Center(child: Text('Merci pour votre paiement !', style: TextStyle(fontStyle: FontStyle.italic, fontWeight: FontWeight.w700, color: fkBleuVif, fontSize: 14))),
        const SizedBox(height: 8),
        const Align(alignment: Alignment.centerRight, child: Text('La Direction', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
      ]),
    );
  }

  // ── Filtres de recherche ────────────────────────────────────
  Widget _panneauFiltres() {
    Widget ligne(String l, Widget w) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [SizedBox(width: 100, child: Text(l, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))), Expanded(child: w)]),
        );
    return FkPanneau(
      titre: 'Filtres de recherche',
      icone: Icons.filter_alt_rounded,
      child: Column(children: [
        ligne(
          'Période :',
          InkWell(
            onTap: _choisirPeriode,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
              child: Row(children: [
                const Icon(Icons.calendar_today_rounded, size: 18, color: fkBleuVif),
                const SizedBox(width: 8),
                Expanded(child: Text('Du ${_jour(_periode.start.toIso8601String())} au ${_jour(_periode.end.toIso8601String())}', style: const TextStyle(fontSize: 13.5))),
              ]),
            ),
          ),
        ),
        ligne('Étudiant :', TextField(controller: _q, onSubmitted: (_) => _recharger(), decoration: fkDeco(indice: 'Nom ou matricule…'))),
        ligne('Type de frais :', FkSelect<String>(libelle: '', valeur: _type, options: const ['tous', 'inscription', 'scolarite'], texte: (v) => v == 'tous' ? 'Tous' : (v == 'inscription' ? 'Inscription' : 'Scolarité'), onChange: (v) => setState(() => _type = v))),
        ligne('Statut :', FkSelect<String>(libelle: '', valeur: _statut, options: const ['valide', 'annule', 'tous'], texte: (v) => v == 'tous' ? 'Tous' : (v == 'valide' ? 'Validé' : 'Annulé'), onChange: (v) => setState(() => _statut = v))),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () {
              setState(() {
                _selection = null;
                _recuApercu = null;
              });
              _recharger();
            },
            icon: const Icon(Icons.search_rounded, size: 20),
            label: const Text('Rechercher', style: TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(vertical: 15)),
          ),
        ),
      ]),
    );
  }

  // ── Rapports disponibles ────────────────────────────────────
  Widget _panneauRapports() {
    final tuiles = <Widget>[
      FkTuile(icone: Icons.print_rounded, libelle: 'Liste des reçus (PDF)', onTap: _listeRecus),
      FkTuile(icone: Icons.table_chart_rounded, libelle: 'Export Excel (Encaissements)', couleur: finVert, onTap: _exportExcel),
      if (FinDroits.peut('rapport')) FkTuile(icone: Icons.pie_chart_rounded, libelle: 'Bilan financier (Annuel)', couleur: const Color(0xFF6D4AFF), onTap: _bilan),
      if (FinDroits.peut('rapport')) FkTuile(icone: Icons.trending_up_rounded, libelle: 'Rapport des impayés', onTap: _impayes),
      if (FinDroits.peut('rapport')) FkTuile(icone: Icons.groups_rounded, libelle: 'Rapport par filière', couleur: finVert, onTap: _parFiliere),
      if (FinDroits.peut('depenses')) FkTuile(icone: Icons.account_balance_wallet_rounded, libelle: 'Rapport des dépenses', couleur: const Color(0xFF6D4AFF), onTap: _rapportDepenses),
    ];
    return KeyedSubtree(
      key: _cleRapports,
      child: FkPanneau(
        titre: 'Rapports disponibles',
        icone: Icons.bar_chart_rounded,
        child: LayoutBuilder(builder: (context, b) {
          final cols = b.maxWidth >= 420 ? 3 : 2;
          final w = (b.maxWidth - 10 * (cols - 1)) / cols;
          return Wrap(spacing: 10, runSpacing: 10, children: [for (final t in tuiles) SizedBox(width: w, child: t)]);
        }),
      ),
    );
  }

  // ── Derniers reçus émis ─────────────────────────────────────
  Widget _panneauDerniers() {
    final l = _recus.take(_toutVoir ? 100 : 5).toList();
    return FkPanneau(
      titre: 'Derniers reçus émis',
      icone: Icons.event_note_rounded,
      padding: EdgeInsets.zero,
      action: TextButton(
        onPressed: () => setState(() => _toutVoir = !_toutVoir),
        child: Text(_toutVoir ? 'Réduire ↑' : 'Voir tout →', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      child: FkTableau(
        colonnes: const ['#', 'Date', 'Étudiant', 'Type de frais', 'Montant (FCFA)', 'Moyen', 'Statut', 'Action'],
        poids: const [1, 3, 4, 3, 3, 3, 3, 2],
        largeurMin: 780,
        vide: 'Aucun reçu pour ces filtres.',
        lignes: [
          for (var i = 0; i < l.length; i++)
            [
              fkCell('${i + 1}'),
              fkCell(_jour(l[i]['date'])),
              fkCell('${'${l[i]['nom'] ?? ''}'.toUpperCase()} ${l[i]['prenoms'] ?? ''}', gras: true),
              fkCell(_typeFrais(l[i])),
              fkCell(fcfa(l[i]['montant'], unite: false), gras: true),
              fkCell(kModes['${l[i]['mode']}'] ?? '${l[i]['mode']}'),
              l[i]['statut'] == 'reussi' ? FkEtiquette.vert('✔ Validé') : FkEtiquette.rouge('Annulé'),
              IconButton(tooltip: 'Voir le reçu', visualDensity: VisualDensity.compact, icon: const Icon(Icons.visibility_outlined, color: fkBleuVif), onPressed: () => _choisir(l[i])),
            ],
        ],
      ),
    );
  }
}
