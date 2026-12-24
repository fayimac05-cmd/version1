// lib/admin/finance_depenses_page.dart
// Dépenses (d'après la maquette) : indicateurs, nouvelle dépense avec pièce justificative,
// liste, répartition par catégorie, dépenses par mois, actions rapides.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';

class FinanceDepensesPage extends StatefulWidget {
  final String? annee;
  const FinanceDepensesPage({super.key, required this.annee});
  @override
  State<FinanceDepensesPage> createState() => _FinanceDepensesPageState();
}

class _FinanceDepensesPageState extends State<FinanceDepensesPage> {
  List<Map<String, dynamic>> _lignes = [];
  bool _charge = true;
  String? _erreur;

  // Formulaire
  String _categorie = 'materiel';
  String _mode = 'especes';
  DateTime _date = DateTime.now();
  final _libelle = TextEditingController();
  final _montant = TextEditingController();
  final _observation = TextEditingController();
  Uint8List? _fichier;
  String? _nomFichier;
  bool _envoi = false;
  final _cleForm = GlobalKey();

  // Liste
  bool _toutVoir = false;
  int _page = 0;

  static const _formCategories = ['pedagogique', 'materiel', 'fournitures', 'entretien', 'charges', 'transport', 'autre'];
  static const _libelles = {
    'pedagogique': 'Frais pédagogiques',
    'materiel': 'Matériel',
    'fournitures': 'Fournitures',
    'entretien': 'Entretien',
    'charges': 'Charges',
    'transport': 'Transport',
    'autre': 'Autres',
    'salaires': 'Salaires',
    'loyer': 'Loyer',
    'maintenance': 'Maintenance',
    'eau_electricite': 'Eau et électricité',
    'communication': 'Communication',
  };
  static const _pastilles = {
    'pedagogique': (Color(0xFFE6E0FF), Color(0xFF5B3FD0)),
    'materiel': (Color(0xFFD6E6FF), Color(0xFF1D4ED8)),
    'fournitures': (Color(0xFFCDEFD8), Color(0xFF166534)),
    'entretien': (Color(0xFFFFE3B0), Color(0xFF9A5B00)),
    'charges': (Color(0xFFE6DDFB), Color(0xFF6D28D9)),
    'transport': (Color(0xFFCDEFF4), Color(0xFF0E7490)),
    'maintenance': (Color(0xFFFFE3B0), Color(0xFF9A5B00)),
  };
  static const _coulPart = [Color(0xFF1D6FF2), Color(0xFF16A34A), Color(0xFFF5B800), Color(0xFF7C3AED), Color(0xFFEF4444), Color(0xFF64748B)];
  static const _moisCourts = ['Janv', 'Févr', 'Mars', 'Avr', 'Mai', 'Juin', 'Juil', 'Août', 'Sept', 'Oct', 'Nov', 'Déc'];

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  @override
  void dispose() {
    _libelle.dispose();
    _montant.dispose();
    _observation.dispose();
    super.dispose();
  }

  Future<void> _recharger() async {
    final r = await FinanceService.depenses(widget.annee);
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (r['success'] == true) {
        _lignes = ((r['data'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _erreur = null;
      } else {
        _erreur = '${r['message']}';
      }
    });
  }

  // ── Utilitaires ─────────────────────────────────────────────
  String _lib(dynamic c) => _libelles['$c'] ?? '$c';

  String _jour(dynamic iso) {
    final s = '$iso';
    if (s.length >= 10) return '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}';
    return s;
  }

  String _court(num v) {
    String f(num x, int d) => x.toStringAsFixed(d).replaceAll('.', ',');
    if (v >= 1000000) return '${f(v / 1000000, v % 1000000 == 0 ? 0 : 1)}M';
    if (v >= 1000) return '${f(v / 1000, 0)}k';
    return f(v, 0);
  }

  bool _estImage(dynamic url) {
    final u = '$url'.toLowerCase().split('?').first;
    return u.endsWith('.jpg') || u.endsWith('.jpeg') || u.endsWith('.png') || u.endsWith('.webp') || u.contains('/image/upload/') && !u.endsWith('.pdf');
  }

  bool _aJustificatif(Map<String, dynamic> d) => '${d['justificatif_url'] ?? ''}'.isNotEmpty;

  Map<String, num> get _parCategorie {
    final m = <String, num>{};
    for (final d in _lignes) {
      m['${d['categorie']}'] = (m['${d['categorie']}'] ?? 0) + finNum(d['montant']);
    }
    return m;
  }

  Future<void> _choisirDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 366)));
    if (d != null) setState(() => _date = d);
  }

  Future<void> _choisirFichier() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'], withData: true);
    if (res == null || res.files.isEmpty || res.files.first.bytes == null) return;
    setState(() {
      _fichier = res.files.first.bytes;
      _nomFichier = res.files.first.name;
    });
  }

  void _versLeFormulaire() {
    final c = _cleForm.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  Future<void> _gererBudgets() async {
    final ok = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => _DialogBudgets(annee: widget.annee, libelles: _libelles));
    if (ok == true && mounted) finMessage(context, 'Budgets enregistrés.');
  }

  // Après une dépense : prévient si la catégorie dépasse son budget de l'année.
  Future<void> _alerteBudget(String cat) async {
    final r = await FinanceService.budgets(widget.annee);
    if (!mounted || r['success'] != true) return;
    for (final c in (r['categories'] as List? ?? const [])) {
      if (c['cle'] == cat && finNum(c['budget']) > 0 && finNum(c['depense']) > finNum(c['budget'])) {
        finMessage(context, 'Attention : le budget « ${_libelles[cat] ?? cat} » est dépassé (${fcfa(c['depense'])} sur ${fcfa(c['budget'])}).', erreur: true);
      }
    }
  }

  Future<void> _enregistrer() async {
    final m = int.tryParse(_montant.text.replaceAll(' ', ''));
    if (_libelle.text.trim().isEmpty) {
      finMessage(context, 'Saisis le libellé de la dépense.', erreur: true);
      return;
    }
    if (m == null || m <= 0) {
      finMessage(context, 'Indique un montant supérieur à 0.', erreur: true);
      return;
    }
    if (_fichier == null) {
      finMessage(context, 'Ajoute la pièce justificative (facture, reçu…).', erreur: true);
      return;
    }
    setState(() => _envoi = true);
    final up = await FinanceService.televerserJustificatif(_fichier!, _nomFichier ?? 'justificatif.pdf');
    if (!mounted) return;
    if (up['success'] != true) {
      setState(() => _envoi = false);
      finMessage(context, '${up['message']}', erreur: true);
      return;
    }
    final r = await FinanceService.creerDepense({
      'libelle': _libelle.text.trim(),
      'categorie': _categorie,
      'montant': m,
      'date_depense': dateIso(_date),
      'mode': _mode,
      'observation': _observation.text.trim(),
      'justificatif_url': up['url'],
    });
    if (!mounted) return;
    setState(() => _envoi = false);
    if (r['success'] == true) {
      finMessage(context, 'Dépense enregistrée.');
      _alerteBudget(_categorie);
      _libelle.clear();
      _montant.clear();
      _observation.clear();
      setState(() {
        _fichier = null;
        _nomFichier = null;
      });
      _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _ouvrirUrl(dynamic url) async {
    final u = Uri.tryParse('$url');
    if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  Future<void> _detail(Map<String, dynamic> d) async {
    final suppr = FinDroits.peut('annuler');
    final oui = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Dépense'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _ligne('Date', _jour(d['date_depense'])),
          _ligne('Catégorie', _lib(d['categorie'])),
          _ligne('Libellé', '${d['libelle']}'),
          _ligne('Montant', fcfa(d['montant'])),
          if (d['mode'] != null) _ligne('Mode', kModes['${d['mode']}'] ?? '${d['mode']}'),
          if ('${d['observation'] ?? ''}'.isNotEmpty) _ligne('Observation', '${d['observation']}'),
          if (d['created_by'] != null) _ligne('Saisie par', '${d['created_by']}'),
        ]),
        actions: [
          if (_aJustificatif(d))
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                _ouvrirUrl(d['justificatif_url']);
              },
              child: const Text('Voir le justificatif'),
            ),
          if (suppr) TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer', style: TextStyle(color: finRouge))),
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer')),
        ],
      ),
    );
    if (oui != true || !mounted) return;
    final ok = await finConfirmer(context, 'Supprimer cette dépense ?', '${d['libelle']} – ${fcfa(d['montant'])}', oui: 'Supprimer', danger: true);
    if (!ok || !mounted) return;
    final r = await FinanceService.supprimerDepense(d['id']);
    if (!mounted) return;
    finMessage(context, r['success'] == true ? 'Dépense supprimée.' : '${r['message']}', erreur: r['success'] != true);
    _recharger();
  }

  Widget _ligne(String l, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 90, child: Text(l, style: const TextStyle(color: finGris, fontSize: 13))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
        ]),
      );

  // ── Exports ─────────────────────────────────────────────────
  Future<void> _copierCsv() async {
    String c(dynamic v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
    final b = StringBuffer('Date;Categorie;Libelle;Montant;Mode;Justificatif\n');
    for (final d in _lignes) {
      b.writeln([_jour(d['date_depense']), c(_lib(d['categorie'])), c(d['libelle']), finNum(d['montant']).round(), c(kModes['${d['mode']}'] ?? ''), _aJustificatif(d) ? 'Oui' : 'Non'].join(';'));
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    if (mounted) finMessage(context, 'Dépenses copiées : colle-les dans Excel (Ctrl+V).');
  }

  Future<Uint8List> _pdf() async {
    final doc = pw.Document();
    pw.Widget cell(String t, {bool gras = false, pw.Alignment? al}) => pw.Container(
          alignment: al,
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: pw.Text(finL1(t), style: pw.TextStyle(fontSize: 8, fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal)),
        );
    final total = _lignes.fold<num>(0, (s, d) => s + finNum(d['montant']));
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (c) => [
        pw.Text('Rapport des depenses', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.Text(finL1('Annee ${widget.annee ?? ''}  -  Total : ${fcfa(total)}  -  ${_lignes.length} operations'), style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        pw.SizedBox(height: 8),
        pw.Table(
          border: pw.TableBorder.all(width: 0.4, color: PdfColors.grey500),
          columnWidths: const {0: pw.FixedColumnWidth(58), 1: pw.FlexColumnWidth(2), 2: pw.FlexColumnWidth(4), 3: pw.FixedColumnWidth(70), 4: pw.FlexColumnWidth(2), 5: pw.FixedColumnWidth(60)},
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey300), children: [for (final t in ['Date', 'Categorie', 'Libelle', 'Montant', 'Mode', 'Justificatif']) cell(t, gras: true)]),
            for (final d in _lignes)
              pw.TableRow(children: [
                cell(_jour(d['date_depense'])),
                cell(_lib(d['categorie'])),
                cell('${d['libelle']}'),
                cell(fcfa(d['montant'], unite: false), al: pw.Alignment.centerRight),
                cell(kModes['${d['mode']}'] ?? ''),
                cell(_aJustificatif(d) ? 'Oui' : 'Non'),
              ]),
          ],
        ),
      ],
    ));
    return doc.save();
  }

  Future<void> _imprimer() async => Printing.layoutPdf(onLayout: (_) async => await _pdf(), name: 'Rapport_depenses.pdf');

  Future<void> _exporter() async {
    final choix = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Exporter les dépenses'), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(c, 'excel'), child: const Text('Copier pour Excel')),
        SimpleDialogOption(onPressed: () => Navigator.pop(c, 'pdf'), child: const Text('Télécharger en PDF')),
      ]),
    );
    if (choix == 'excel') await _copierCsv();
    if (choix == 'pdf') await Printing.sharePdf(bytes: await _pdf(), filename: 'Rapport_depenses.pdf');
  }

  void _detailCategories() {
    final m = _parCategorie.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = m.fold<num>(0, (s, e) => s + e.value);
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Détail par catégorie'),
        content: SizedBox(
          width: 360,
          child: m.isEmpty
              ? const Text('Aucune dépense.')
              : ListView(shrinkWrap: true, children: [
                  for (final e in m)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(_lib(e.key), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${(e.value / total * 100).toStringAsFixed(1).replaceAll('.', ',')} %'),
                      trailing: Text(fcfa(e.value), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  const Divider(),
                  ListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('Total', style: TextStyle(fontWeight: FontWeight.w900)), trailing: Text(fcfa(total), style: const TextStyle(fontWeight: FontWeight.w900))),
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer'))],
      ),
    );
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
        final form = _panneauFormulaire();
        final liste = _panneauListe();
        final repartition = _panneauRepartition();
        final parMois = _panneauParMois();
        final actions = _panneauActions();
        return RefreshIndicator(
          onRefresh: _recharger,
          child: ListView(padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
            FkEntete(
              icone: Icons.payments_rounded,
              titre: 'Dépenses',
              sousTitre: "Gérez les sorties d'argent de l'administration. Année ${widget.annee ?? ''}.",
              libelleBouton: 'Nouvelle dépense',
              onBouton: _versLeFormulaire,
            ),
            const SizedBox(height: 16),
            _kpis(),
            const SizedBox(height: 16),
            if (large)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 380, child: form), const SizedBox(width: 16), Expanded(child: liste)])
            else ...[form, const SizedBox(height: 14), liste],
            const SizedBox(height: 16),
            if (large)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 4, child: repartition),
                const SizedBox(width: 16),
                Expanded(flex: 5, child: parMois),
                const SizedBox(width: 16),
                Expanded(flex: 3, child: actions),
              ])
            else ...[repartition, const SizedBox(height: 14), parMois, const SizedBox(height: 14), actions],
          ]),
        );
      }),
    );
  }

  Widget _kpis() {
    final total = _lignes.fold<num>(0, (s, d) => s + finNum(d['montant']));
    final now = DateTime.now();
    final cle = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final mois = _lignes.where((d) => '${d['date_depense']}'.startsWith(cle)).fold<num>(0, (s, d) => s + finNum(d['montant']));
    final avec = _lignes.where(_aJustificatif).length;
    final pct = _lignes.isEmpty ? 0.0 : avec / _lignes.length;
    return FkRangeeKpi(cartes: [
      FkKpi(icone: Icons.savings_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: 'Total des dépenses (année)', valeur: fcfa(total), note: 'Année ${widget.annee ?? ''}'),
      FkKpi(icone: Icons.event_note_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: "Nombre d'opérations", valeur: '${_lignes.length}', note: 'Dépenses enregistrées'),
      FkKpi(icone: Icons.account_balance_wallet_rounded, couleur: finOrange, fond: const Color(0xFFFFEBC9), titre: 'Dépenses ce mois', valeur: fcfa(mois), note: 'Mois en cours'),
      FkKpi(
        icone: Icons.fact_check_rounded,
        couleur: const Color(0xFF6D4AFF),
        fond: const Color(0xFFEDE6FF),
        titre: 'Justificatifs fournis',
        valeur: '$avec / ${_lignes.length}',
        note: '${(pct * 100).round()} %',
        progression: pct,
      ),
    ]);
  }

  // ── Nouvelle dépense ────────────────────────────────────────
  Widget _panneauFormulaire() {
    return KeyedSubtree(
      key: _cleForm,
      child: FkPanneau(
        titre: 'Nouvelle dépense',
        icone: Icons.add_circle_outline_rounded,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FkSelect<String>(libelle: 'Catégorie', requis: true, valeur: _categorie, options: _formCategories, icone: Icons.school_rounded, texte: _lib, onChange: (v) => setState(() => _categorie = v)),
          const SizedBox(height: 10),
          FkChamp(libelle: 'Libellé', requis: true, controller: _libelle, indice: 'Achat de matériel informatique'),
          const SizedBox(height: 10),
          FkChamp(libelle: 'Montant', requis: true, controller: _montant, type: TextInputType.number, suffixe: 'FCFA'),
          const SizedBox(height: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const FkLibelle('Date de dépense', requis: true),
            InkWell(
              onTap: _choisirDate,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
                child: Row(children: [
                  const Icon(Icons.calendar_today_rounded, size: 18, color: fkBleuVif),
                  const SizedBox(width: 8),
                  Text(_jour(dateIso(_date)), style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          FkSelect<String>(libelle: 'Mode de paiement', valeur: _mode, options: FinParams.modes(kModes.keys), icone: Icons.account_balance_wallet_outlined, texte: (v) => kModes[v] ?? v, onChange: (v) => setState(() => _mode = v)),
          const SizedBox(height: 10),
          const FkLibelle('Pièce justificative', requis: true),
          Row(children: [
            OutlinedButton(
              onPressed: _choisirFichier,
              style: OutlinedButton.styleFrom(foregroundColor: fkBleuVif, side: const BorderSide(color: fkBleuVif)),
              child: const Text('Choisir un fichier'),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(_nomFichier ?? 'PDF, JPG ou PNG', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _nomFichier == null ? finGris : finTexte, fontSize: 13))),
            if (_nomFichier != null) const Icon(Icons.check_rounded, color: finVert),
          ]),
          const SizedBox(height: 10),
          FkChamp(libelle: 'Observation (optionnelle)', controller: _observation, lignes: 2, indice: 'Informations complémentaires…'),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _envoi ? null : _enregistrer,
            icon: _envoi ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check_rounded, size: 20),
            label: const Text('Enregistrer la dépense', style: TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(vertical: 16)),
          ),
        ]),
      ),
    );
  }

  // ── Liste des dépenses récentes ─────────────────────────────
  Widget _panneauListe() {
    final parPage = _toutVoir ? 50 : 6;
    final pages = (_lignes.length / parPage).ceil().clamp(1, 9999);
    final page = _page.clamp(0, pages - 1);
    final debut = page * parPage;
    final vue = _lignes.skip(debut).take(parPage).toList();
    return FkPanneau(
      titre: 'Liste des dépenses récentes',
      icone: Icons.list_alt_rounded,
      padding: EdgeInsets.zero,
      action: TextButton(
        onPressed: () => setState(() {
          _toutVoir = !_toutVoir;
          _page = 0;
        }),
        child: Text(_toutVoir ? 'Réduire ↑' : 'Voir tout →', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FkTableau(
          colonnes: const ['#', 'Date', 'Catégorie', 'Libellé', 'Montant', 'Mode', 'Justificatif', 'Statut', 'Action'],
          poids: const [1, 3, 3, 4, 3, 3, 2, 3, 2],
          largeurMin: 860,
          vide: 'Aucune dépense enregistrée.',
          lignes: [
            for (var i = 0; i < vue.length; i++)
              [
                fkCell('${debut + i + 1}'),
                fkCell(_jour(vue[i]['date_depense'])),
                _pastille('${vue[i]['categorie']}'),
                fkCell('${vue[i]['libelle']}'),
                fkCell(fcfa(vue[i]['montant'], unite: false), gras: true),
                fkCell(kModes['${vue[i]['mode']}'] ?? '—'),
                _aJustificatif(vue[i])
                    ? IconButton(tooltip: 'Voir le justificatif', visualDensity: VisualDensity.compact, icon: _estImage(vue[i]['justificatif_url']) ? const Icon(Icons.image_rounded, color: fkBleuVif) : const Icon(Icons.picture_as_pdf_rounded, color: finRouge), onPressed: () => _ouvrirUrl(vue[i]['justificatif_url']))
                    : const Text('—', style: TextStyle(color: finGris)),
                FkEtiquette.vert('Validée'),
                IconButton(tooltip: 'Détail', visualDensity: VisualDensity.compact, icon: const Icon(Icons.visibility_outlined, color: fkBleuVif), onPressed: () => _detail(vue[i])),
              ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 6, children: [
            Text(_lignes.isEmpty ? 'Aucune entrée' : 'Affichage de ${debut + 1} à ${debut + vue.length} sur ${_lignes.length} dépenses', style: const TextStyle(fontSize: 12.5, color: finTexte)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(visualDensity: VisualDensity.compact, onPressed: page > 0 ? () => setState(() => _page = page - 1) : null, icon: const Icon(Icons.chevron_left_rounded)),
              Text('${page + 1} / $pages', style: const TextStyle(fontWeight: FontWeight.w800, color: fkMarine)),
              IconButton(visualDensity: VisualDensity.compact, onPressed: page < pages - 1 ? () => setState(() => _page = page + 1) : null, icon: const Icon(Icons.chevron_right_rounded)),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _pastille(String cat) {
    final p = _pastilles[cat] ?? (const Color(0xFFE2E8F0), const Color(0xFF475569));
    return Align(alignment: Alignment.centerLeft, child: FkEtiquette(_lib(cat), fond: p.$1, encre: p.$2));
  }

  // ── Répartition des dépenses ────────────────────────────────
  Widget _panneauRepartition() {
    final tri = _parCategorie.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = tri.fold<num>(0, (s, e) => s + e.value);
    final parts = <MapEntry<String, num>>[...tri.take(4)];
    if (tri.length > 4) parts.add(MapEntry('autre', tri.skip(4).fold<num>(0, (s, e) => s + e.value)));
    return FkPanneau(
      titre: 'Répartition des dépenses',
      icone: Icons.pie_chart_rounded,
      child: total <= 0
          ? const Padding(padding: EdgeInsets.all(16), child: Text('Aucune dépense.', style: TextStyle(color: finGris)))
          : LayoutBuilder(builder: (context, c) {
              final anneau = FkAnneau(
                taille: 140,
                valeurs: [for (final p in parts) p.value.toDouble()],
                couleurs: [for (var i = 0; i < parts.length; i++) _coulPart[i % _coulPart.length]],
                centre: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_court(total), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: fkMarine)),
                  const Text('FCFA', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fkMarine)),
                ]),
              );
              final legende = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < parts.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: _coulPart[i % _coulPart.length], shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(i == 4 ? 'Autres' : _lib(parts[i].key), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                      Text('${(parts[i].value / total * 100).round()} %', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    ]),
                  ),
              ]);
              if (c.maxWidth < 300) return Column(children: [anneau, const SizedBox(height: 10), legende]);
              return Row(children: [anneau, const SizedBox(width: 14), Expanded(child: legende)]);
            }),
    );
  }

  // ── Dépenses par mois ───────────────────────────────────────
  Widget _panneauParMois() {
    final now = DateTime.now();
    final m = <String, num>{};
    for (final d in _lignes) {
      final k = '${d['date_depense']}'.length >= 7 ? '${d['date_depense']}'.substring(0, 7) : '';
      if (k.isNotEmpty) m[k] = (m[k] ?? 0) + finNum(d['montant']);
    }
    final cles = m.keys.toList()..sort();
    var debutAnnee = now.month >= 9 ? now.year : now.year - 1;
    final a = RegExp(r'(\d{4})').firstMatch(widget.annee ?? '');
    if (a != null) debutAnnee = int.parse(a.group(1)!);
    final mois = <String>[];
    for (var i = 0; i < 12; i++) {
      final mm = ((8 + i) % 12) + 1;
      final yy = debutAnnee + (8 + i) ~/ 12;
      mois.add('$yy-${mm.toString().padLeft(2, '0')}');
    }
    final cleNow = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    var fin = mois.indexOf(cleNow);
    if (fin < 0) fin = cles.isEmpty ? 5 : mois.lastIndexWhere((k) => m.containsKey(k)).clamp(0, 11);
    final vue = mois.sublist((fin - 5).clamp(0, 11), (fin + 1).clamp(1, 12));
    num max = 0;
    for (final k in vue) {
      if ((m[k] ?? 0) > max) max = m[k]!;
    }
    const h = 130.0;
    return FkPanneau(
      titre: 'Dépenses par mois',
      icone: Icons.bar_chart_rounded,
      child: SizedBox(
        height: h + 44,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          for (final k in vue)
            Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Text((m[k] ?? 0) > 0 ? _court(m[k]!) : '', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fkMarine)),
              const SizedBox(height: 3),
              Container(
                width: 26,
                height: max <= 0 ? 2 : ((m[k] ?? 0) / max * h).toDouble().clamp(2.0, h),
                decoration: BoxDecoration(color: fkBleuVif, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
              ),
              const SizedBox(height: 6),
              Text(_moisCourts[(int.parse(k.substring(5)) - 1)], style: const TextStyle(fontSize: 11.5, color: finTexte)),
            ]),
        ]),
      ),
    );
  }

  // ── Actions rapides ─────────────────────────────────────────
  Widget _panneauActions() {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: fkBordure)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: const BoxDecoration(color: fkMarine, borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
          child: const Row(children: [
            Icon(Icons.bolt_rounded, color: Colors.white),
            SizedBox(width: 8),
            Text('Actions rapides', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Colors.white)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Row(children: [
              Expanded(child: FkTuile(icone: Icons.print_rounded, libelle: 'Imprimer le rapport', onTap: _imprimer)),
              const SizedBox(width: 10),
              Expanded(child: FkTuile(icone: Icons.download_rounded, libelle: 'Exporter (Excel / PDF)', onTap: _exporter)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: FkTuile(icone: Icons.bar_chart_rounded, libelle: 'Voir le détail par catégorie', onTap: _detailCategories)),
              const SizedBox(width: 10),
              Expanded(child: FkTuile(icone: Icons.settings_rounded, libelle: 'Gérer les budgets', onTap: _gererBudgets)),
            ]),
          ]),
        ),
      ]),
    );
  }
}


// ═══ Budgets par catégorie ══════════════════════════════════════
class _DialogBudgets extends StatefulWidget {
  final String? annee;
  final Map<String, String> libelles;
  const _DialogBudgets({required this.annee, required this.libelles});
  @override
  State<_DialogBudgets> createState() => _DialogBudgetsState();
}

class _DialogBudgetsState extends State<_DialogBudgets> {
  List<Map<String, dynamic>> _cats = [];
  final Map<String, TextEditingController> _champs = {};
  bool _charge = true;
  bool _envoi = false;
  String? _erreur;

  bool get _peutModifier => FinDroits.peut('grille');

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final c in _champs.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    final r = await FinanceService.budgets(widget.annee);
    if (!mounted) return;
    if (r['success'] != true) {
      setState(() {
        _charge = false;
        _erreur = '${r['message']}';
      });
      return;
    }
    final l = ((r['categories'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    for (final c in l) {
      final b = finNum(c['budget']).round();
      _champs['${c['cle']}'] = TextEditingController(text: b == 0 ? '' : '$b');
    }
    setState(() {
      _cats = l;
      _charge = false;
      _erreur = r['table_manquante'] == true ? "La table des budgets n'existe pas encore : lance le SQL dans Supabase avant d'enregistrer." : null;
    });
  }

  num _budget(String cle) => num.tryParse(_champs[cle]?.text.replaceAll(RegExp(r'[^0-9]'), '') ?? '') ?? 0;

  Future<void> _enregistrer() async {
    setState(() => _envoi = true);
    final r = await FinanceService.enregistrerBudgets(widget.annee, {for (final c in _cats) '${c['cle']}': _budget('${c['cle']}')});
    if (!mounted) return;
    setState(() => _envoi = false);
    if (r['success'] == true) {
      Navigator.pop(context, true);
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    num totBudget = 0, totDepense = 0;
    for (final c in _cats) {
      totBudget += _budget('${c['cle']}');
      totDepense += finNum(c['depense']);
    }
    return AlertDialog(
      title: Text('Budgets des dépenses — ${widget.annee ?? ''}'),
      content: SizedBox(
        width: 620,
        height: 480,
        child: _charge
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                FkInfo(_peutModifier ? "Fixe un budget annuel par catégorie (laisse vide si aucun). La barre montre la part déjà dépensée cette année. Une alerte s'affiche à l'enregistrement d'une dépense qui dépasse son budget." : 'Lecture seule : seul le Responsable Finance peut modifier les budgets.'),
                if (_erreur != null) ...[const SizedBox(height: 6), Text(_erreur!, style: const TextStyle(color: finRouge, fontWeight: FontWeight.w700))],
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(children: [
                    for (final c in _cats) _ligne(c),
                  ]),
                ),
                const Divider(),
                Row(children: [
                  Expanded(child: Text('Budget total : ${fcfa(totBudget)}', style: const TextStyle(fontWeight: FontWeight.w800))),
                  Text('Dépensé : ${fcfa(totDepense)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ]),
      ),
      actions: [
        TextButton(onPressed: _envoi ? null : () => Navigator.pop(context, false), child: Text(_peutModifier ? 'Annuler' : 'Fermer')),
        if (_peutModifier) FilledButton(onPressed: (_envoi || _charge) ? null : _enregistrer, child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer')),
      ],
    );
  }

  Widget _ligne(Map<String, dynamic> c) {
    final cle = '${c['cle']}';
    final depense = finNum(c['depense']);
    final budget = _budget(cle);
    final part = budget > 0 ? (depense / budget).toDouble() : 0.0;
    final couleur = part > 1 ? finRouge : (part >= 0.8 ? finOrange : finVert);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        SizedBox(width: 150, child: Text(widget.libelles[cle] ?? '${c['label']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
        SizedBox(
          width: 130,
          child: TextField(controller: _champs[cle], enabled: _peutModifier, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: fkDeco(indice: 'Budget', suffixe: 'FCFA', grise: !_peutModifier)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: budget > 0 ? part.clamp(0.0, 1.0).toDouble() : 0, minHeight: 8, backgroundColor: const Color(0xFFE5EAF3), valueColor: AlwaysStoppedAnimation<Color>(couleur))),
            const SizedBox(height: 3),
            Text(budget > 0 ? '${fcfa(depense)} dépensés (${(part * 100).round()} %)${part > 1 ? ' — dépassé' : ''}' : '${fcfa(depense)} dépensés — pas de budget', style: TextStyle(fontSize: 11.5, color: part > 1 ? finRouge : finGris, fontWeight: part > 1 ? FontWeight.w800 : FontWeight.w500)),
          ]),
        ),
      ]),
    );
  }
}
