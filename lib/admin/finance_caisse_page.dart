// lib/admin/finance_caisse_page.dart
// Caisse & Journal (d'après la maquette) : solde, enregistrement d'une opération (recette ou
// dépense), évolution du solde, journal unifié, opérations récentes, actions rapides.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';
import 'admin_finances_caisse.dart';

class FinanceCaissePage extends StatefulWidget {
  final String? annee;
  const FinanceCaissePage({super.key, required this.annee});
  @override
  State<FinanceCaissePage> createState() => _FinanceCaissePageState();
}

class _FinanceCaissePageState extends State<FinanceCaissePage> {
  Map<String, dynamic>? _d;
  bool _charge = true;
  String? _erreur;

  // Formulaire
  String _type = 'recette';
  String _categorie = 'etudiant';
  String _mode = 'especes';
  DateTime _date = DateTime.now();
  final _montant = TextEditingController();
  final _reference = TextEditingController();
  final _description = TextEditingController();
  bool _envoi = false;
  final _cleForm = GlobalKey();

  // Journal
  String _filtre = 'tout'; // tout | recette | depense
  final _recherche = TextEditingController();
  int _page = 0;
  bool _toutVoir = false;

  static const _libRecette = {
    'etudiant': "Paiement d'un étudiant",
    'location': 'Location',
    'vente': 'Vente',
    'don': 'Don',
    'subvention': 'Subvention',
    'autre': 'Autre recette',
  };
  static const _libDepense = {
    'salaires': 'Salaires',
    'loyer': 'Loyer',
    'fournitures': 'Fournitures',
    'maintenance': 'Maintenance',
    'eau_electricite': 'Eau et électricité',
    'transport': 'Transport',
    'communication': 'Communication',
    'autre': 'Autre',
  };
  static const _moisCourts = ['Janv', 'Févr', 'Mars', 'Avr', 'Mai', 'Juin', 'Juil', 'Août', 'Sept', 'Oct', 'Nov', 'Déc'];

  @override
  void initState() {
    super.initState();
    if (!FinDroits.peut('caisse') && FinDroits.peut('depenses')) {
      _type = 'depense';
      _categorie = 'fournitures';
    } else if (!FinDroits.peut('caisse')) {
      _categorie = 'location';
    }
    _recharger();
  }

  @override
  void dispose() {
    _montant.dispose();
    _reference.dispose();
    _description.dispose();
    _recherche.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _liste(dynamic v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _recharger() async {
    final r = await FinanceService.journalCaisse(widget.annee);
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (r['success'] == true) {
        _d = r;
        _erreur = null;
      } else {
        _erreur = '${r['message']}';
      }
    });
  }

  // ── Utilitaires ─────────────────────────────────────────────
  String _jour(dynamic iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    String d2(int n) => n.toString().padLeft(2, '0');
    return '${d2(d.day)}/${d2(d.month)}/${d.year}';
  }

  String _court(num v) {
    String f(num x, int d) => x.toStringAsFixed(d).replaceAll('.', ',');
    final a = v.abs();
    final signe = v < 0 ? '-' : '';
    if (a >= 1000000) return '$signe${f(a / 1000000, a % 1000000 == 0 ? 0 : 1)} M';
    if (a >= 1000) return '$signe${f(a / 1000, 0)} k';
    return '$signe${f(a, 0)}';
  }

  List<Map<String, dynamic>> get _operations => _liste(_d?['operations']);

  List<Map<String, dynamic>> get _filtrees {
    final q = _recherche.text.trim().toLowerCase();
    return _operations.where((o) {
      if (_filtre != 'tout' && o['type'] != _filtre) return false;
      if (q.isEmpty) return true;
      return '${o['reference']} ${o['description']} ${o['categorie']}'.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _choisirDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 366)));
    if (d != null) setState(() => _date = d);
  }

  Future<void> _ouvrirEncaissement() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: const Text('Encaissement et clôture de caisse')), body: const AdminFinancesCaisse())),
    );
    if (mounted) _recharger();
  }

  void _versLeFormulaire() {
    final c = _cleForm.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  Future<void> _enregistrer() async {
    final m = num.tryParse(_montant.text.trim().replaceAll(' ', '').replaceAll(',', '.'));
    if (m == null || m <= 0) {
      finMessage(context, 'Indique un montant supérieur à 0.', erreur: true);
      return;
    }
    setState(() => _envoi = true);
    final r = await FinanceService.creerOperationCaisse({
      'type': _type,
      'categorie': _categorie,
      'montant': m,
      if (_type == 'recette') 'mode': _mode,
      'reference': _reference.text.trim(),
      'description': _description.text.trim(),
      'date': dateIso(_date),
    });
    if (!mounted) return;
    setState(() => _envoi = false);
    if (r['success'] == true) {
      finMessage(context, _type == 'recette' ? 'Recette enregistrée.' : 'Dépense enregistrée.');
      _montant.clear();
      _reference.clear();
      _description.clear();
      await _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  // ── Exports ─────────────────────────────────────────────────
  String _csv() {
    String c(dynamic v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
    final b = StringBuffer('Date;Type;Categorie;Montant;Reference;Description\n');
    for (final o in _filtrees) {
      b.writeln([_jour(o['date']), o['type'] == 'recette' ? 'Recette' : 'Depense', c(o['categorie']), finNum(o['montant']).round(), c(o['reference']), c(o['description'])].join(';'));
    }
    return b.toString();
  }

  Future<void> _copierCsv() async {
    await Clipboard.setData(ClipboardData(text: _csv()));
    if (mounted) finMessage(context, 'Journal copié : colle-le dans Excel (Ctrl+V).');
  }

  Future<List<int>> _pdf() async {
    final doc = pw.Document();
    pw.Widget cell(String t, {bool gras = false, pw.Alignment? al}) => pw.Container(
          alignment: al,
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: pw.Text(finL1(t), style: pw.TextStyle(fontSize: 8, fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal)),
        );
    final lignes = _filtrees;
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (c) => [
        pw.Text('Caisse et journal des operations', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.Text(finL1('Annee ${widget.annee ?? ''}  -  Solde : ${fcfa(_d?['kpis']?['solde'])}  -  ${lignes.length} operations'), style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        pw.SizedBox(height: 8),
        pw.Table(
          border: pw.TableBorder.all(width: 0.4, color: PdfColors.grey500),
          columnWidths: const {0: pw.FixedColumnWidth(58), 1: pw.FixedColumnWidth(50), 2: pw.FlexColumnWidth(2), 3: pw.FixedColumnWidth(70), 4: pw.FlexColumnWidth(2), 5: pw.FlexColumnWidth(4)},
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey300), children: [for (final t in ['Date', 'Type', 'Categorie', 'Montant', 'Reference', 'Description']) cell(t, gras: true)]),
            for (final o in lignes)
              pw.TableRow(children: [
                cell(_jour(o['date'])),
                cell(o['type'] == 'recette' ? 'Recette' : 'Depense'),
                cell('${o['categorie']}'),
                cell(fcfa(o['montant'], unite: false), al: pw.Alignment.centerRight),
                cell('${o['reference']}'),
                cell('${o['description']}'),
              ]),
          ],
        ),
      ],
    ));
    return doc.save();
  }

  Future<void> _imprimer() async => Printing.layoutPdf(onLayout: (_) async => Uint8List.fromList(await _pdf()), name: 'Journal_caisse.pdf');
  Future<void> _partagerPdf() async => Printing.sharePdf(bytes: Uint8List.fromList(await _pdf()), filename: 'Journal_caisse.pdf');

  // ── Détail / annulation ─────────────────────────────────────
  Future<void> _detail(Map<String, dynamic> o) async {
    final recette = o['type'] == 'recette';
    final versement = o['source'] == 'versement';
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(recette ? 'Recette' : 'Dépense'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _ligne('Date', _jour(o['date'])),
          _ligne('Catégorie', '${o['categorie']}'),
          _ligne('Montant', fcfa(o['montant'])),
          _ligne('Référence', '${o['reference']}'),
          if (o['mode'] != null) _ligne('Mode', kModes['${o['mode']}'] ?? '${o['mode']}'),
          _ligne('Description', '${o['description']}'),
        ]),
        actions: [
          if (versement)
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                ouvrirRecu(context, o['id']);
              },
              child: const Text('Voir le reçu'),
            ),
          if (versement && FinDroits.peut('annuler'))
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                _annuler(o);
              },
              child: const Text('Annuler le versement', style: TextStyle(color: finRouge)),
            ),
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer')),
        ],
      ),
    );
  }

  Widget _ligne(String l, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 90, child: Text(l, style: const TextStyle(color: finGris, fontSize: 13))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
        ]),
      );

  Future<void> _annuler(Map<String, dynamic> o) async {
    final motif = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Annuler ce versement ?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${fcfa(o['montant'])} – ${o['reference']}'),
          const SizedBox(height: 10),
          TextField(controller: motif, decoration: const InputDecoration(labelText: "Motif de l'annulation", border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Retour')),
          FilledButton(onPressed: () => Navigator.pop(c, true), style: FilledButton.styleFrom(backgroundColor: finRouge), child: const Text('Annuler le versement')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (motif.text.trim().length < 3) {
      finMessage(context, "Indique le motif de l'annulation.", erreur: true);
      return;
    }
    final r = await FinanceService.annulerVersement(o['id'], motif.text.trim());
    if (!mounted) return;
    finMessage(context, r['success'] == true ? 'Versement annulé.' : '${r['message']}', erreur: r['success'] != true);
    _recharger();
  }

  // ═══ Interface ═══════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    if (_charge) return const Center(child: CircularProgressIndicator());
    if (_d == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_erreur ?? 'Erreur', style: const TextStyle(color: finRouge)),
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
    final peutEcrire = FinDroits.peut('caisse') || FinDroits.peut('depenses');
    return Container(
      color: fkFond,
      child: LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 1000;
        final formulaire = _panneauFormulaire();
        final courbe = _panneauCourbe();
        final journal = _panneauJournal();
        final cote = Column(children: [_panneauRecentes(), const SizedBox(height: 14), _panneauActions()]);
        return RefreshIndicator(
          onRefresh: _recharger,
          child: ListView(padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
            FkEntete(
              icone: Icons.account_balance_wallet_rounded,
              titre: 'Caisse & Journal',
              sousTitre: 'Suivez les mouvements de caisse et consultez le journal financier. Année ${widget.annee ?? ''}.',
              libelleBouton: peutEcrire ? 'Nouvelle opération' : null,
              onBouton: _versLeFormulaire,
            ),
            const SizedBox(height: 16),
            _kpis(),
            const SizedBox(height: 16),
            if (peutEcrire)
              (large
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 3, child: formulaire), const SizedBox(width: 16), Expanded(flex: 2, child: courbe)])
                  : Column(children: [formulaire, const SizedBox(height: 14), courbe]))
            else
              courbe,
            const SizedBox(height: 16),
            if (large)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 3, child: journal), const SizedBox(width: 16), SizedBox(width: 330, child: cote)])
            else ...[journal, const SizedBox(height: 14), cote],
          ]),
        );
      }),
    );
  }

  Widget _kpis() {
    final k = Map<String, dynamic>.from(_d!['kpis'] as Map);
    final solde = finNum(k['solde']);
    return FkRangeeKpi(cartes: [
      FkKpi(icone: Icons.account_balance_wallet_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: 'Solde actuel de la caisse', valeur: fcfa(solde), note: 'Recettes moins dépenses'),
      FkKpi(icone: Icons.south_west_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Total des recettes (ce mois)', valeur: fcfa(k['recettes_mois']), note: 'Paiements et autres recettes'),
      FkKpi(icone: Icons.north_east_rounded, couleur: finRouge, fond: const Color(0xFFFFE4E4), titre: 'Total des dépenses (ce mois)', valeur: fcfa(k['depenses_mois']), note: 'Toutes catégories'),
      FkKpi(icone: Icons.description_rounded, couleur: const Color(0xFF6D4AFF), fond: const Color(0xFFEDE6FF), titre: 'Solde prévisionnel', valeur: fcfa(k['solde_previsionnel']), note: 'Si tous les restes sont payés'),
    ]);
  }

  // ── Formulaire ──────────────────────────────────────────────
  Widget _panneauFormulaire() {
    final types = <String>[if (FinDroits.peut('caisse')) 'recette', if (FinDroits.peut('depenses')) 'depense'];
    final cats = _type == 'recette' ? _libRecette.keys.toList() : _libDepense.keys.toList();
    final etudiant = _type == 'recette' && _categorie == 'etudiant';
    Widget champ(Widget w) => LayoutBuilder(builder: (c, b) => SizedBox(width: b.maxWidth >= 520 ? (b.maxWidth - 14) / 2 : b.maxWidth, child: w));
    return KeyedSubtree(
      key: _cleForm,
      child: FkPanneau(
        titre: 'Enregistrer une opération',
        icone: Icons.add_circle_outline_rounded,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LayoutBuilder(builder: (context, b) {
            final deux = b.maxWidth >= 520;
            Widget l(Widget w) => SizedBox(width: deux ? (b.maxWidth - 14) / 2 : b.maxWidth, child: w);
            return Wrap(spacing: 14, runSpacing: 12, children: [
              l(FkSelect<String>(
                libelle: "Type d'opération",
                requis: true,
                valeur: _type,
                options: types,
                texte: (v) => v == 'recette' ? 'Recette' : 'Dépense',
                onChange: (v) => setState(() {
                  _type = v;
                  _categorie = v == 'recette' ? 'etudiant' : 'fournitures';
                }),
              )),
              l(FkSelect<String>(
                libelle: 'Catégorie',
                requis: true,
                valeur: _categorie,
                options: cats,
                texte: (v) => (_type == 'recette' ? _libRecette[v] : _libDepense[v]) ?? v,
                onChange: (v) => setState(() => _categorie = v),
              )),
              if (etudiant)
                SizedBox(
                  width: b.maxWidth,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const FkInfo("Le paiement d'un étudiant s'enregistre depuis sa fiche : le reçu et sa situation sont mis à jour automatiquement."),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _ouvrirEncaissement,
                      icon: const Icon(Icons.credit_card_rounded, size: 18),
                      label: const Text("Encaisser un étudiant"),
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A), padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
                    ),
                  ]),
                )
              else ...[
                l(FkChamp(libelle: 'Montant (FCFA)', requis: true, controller: _montant, type: TextInputType.number, suffixe: 'FCFA')),
                if (_type == 'recette')
                  l(FkSelect<String>(libelle: 'Mode de paiement', valeur: _mode, options: kModes.keys.toList(), texte: (v) => kModes[v] ?? v, onChange: (v) => setState(() => _mode = v)))
                else
                  l(FkChamp(libelle: 'Référence', controller: _reference, indice: 'DEP-2026-001')),
                if (_type == 'recette') l(FkChamp(libelle: 'Référence', controller: _reference, indice: 'REC-2026-001')),
                l(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const FkLibelle('Date', requis: true),
                  InkWell(
                    onTap: _choisirDate,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
                      child: Row(children: [
                        const Icon(Icons.calendar_today_rounded, size: 18, color: fkBleuVif),
                        const SizedBox(width: 8),
                        Text(_jour(_date.toIso8601String()), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ])),
                SizedBox(width: b.maxWidth, child: FkChamp(libelle: 'Description', controller: _description, lignes: 2, indice: _type == 'recette' ? 'Ex. : location de la salle' : 'Ex. : achat de papier')),
              ],
            ]);
          }),
          if (!etudiant) ...[
            const SizedBox(height: 16),
            Center(
              child: FilledButton.icon(
                onPressed: _envoi ? null : _enregistrer,
                icon: _envoi ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check_rounded, size: 20),
                label: const Text("Enregistrer l'opération", style: TextStyle(fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 16)),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  // ── Évolution du solde ──────────────────────────────────────
  Widget _panneauCourbe() {
    final mensuel = _liste(_d!['mensuel']);
    final now = DateTime.now();
    final cle = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    var fin = mensuel.indexWhere((m) => m['mois'] == cle);
    if (fin < 1) fin = 5;
    final vue = mensuel.sublist(0, (fin + 1).clamp(2, mensuel.length));
    num r = 0, d = 0;
    final rec = <double>[];
    final dep = <double>[];
    for (final m in vue) {
      r += finNum(m['recettes']);
      d += finNum(m['depenses']);
      rec.add(r.toDouble());
      dep.add(d.toDouble());
    }
    final labels = [for (final m in vue) _moisCourts[((int.tryParse('${m['mois']}'.split('-').last) ?? 1) - 1).clamp(0, 11)]];
    return FkPanneau(
      titre: 'Évolution du solde de caisse',
      icone: Icons.show_chart_rounded,
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _legende(fkBleuVif, 'Recettes (cumul)'),
          const SizedBox(width: 18),
          _legende(const Color(0xFFF59E0B), 'Dépenses (cumul)'),
        ]),
        const SizedBox(height: 10),
        SizedBox(height: 210, child: CustomPaint(size: Size.infinite, painter: _PeintreCourbes(rec, dep, labels, _court))),
      ]),
    );
  }

  Widget _legende(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(t, style: const TextStyle(fontSize: 12, color: finTexte)),
      ]);

  // ── Journal ─────────────────────────────────────────────────
  Widget _panneauJournal() {
    final tous = _filtrees;
    final parPage = _toutVoir ? 50 : 6;
    final pages = (tous.length / parPage).ceil().clamp(1, 9999);
    final page = _page.clamp(0, pages - 1);
    final debut = page * parPage;
    final vue = tous.skip(debut).take(parPage).toList();
    Widget onglet(String v, String t) => InkWell(
          onTap: () => setState(() {
            _filtre = v;
            _page = 0;
          }),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(color: _filtre == v ? fkMarine : Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: fkBordure)),
            child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _filtre == v ? Colors.white : fkMarine)),
          ),
        );
    return FkPanneau(
      titre: 'Journal des opérations',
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
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            onglet('tout', 'Tout'),
            onglet('recette', 'Recettes'),
            onglet('depense', 'Dépenses'),
            SizedBox(
              width: 230,
              child: TextField(
                controller: _recherche,
                onChanged: (_) => setState(() => _page = 0),
                decoration: fkDeco(indice: 'Rechercher une référence…', icone: Icons.search_rounded),
              ),
            ),
          ]),
        ),
        FkTableau(
          colonnes: const ['#', 'Date', 'Type', 'Catégorie', 'Montant (FCFA)', 'Référence', 'Description', 'Action'],
          poids: const [1, 3, 3, 3, 3, 3, 4, 2],
          largeurMin: 820,
          vide: 'Aucune opération.',
          lignes: [
            for (var i = 0; i < vue.length; i++)
              [
                fkCell('${debut + i + 1}'),
                fkCell(_jour(vue[i]['date'])),
                vue[i]['type'] == 'recette' ? FkEtiquette.vert('Recette') : FkEtiquette.rouge('Dépense'),
                fkCell('${vue[i]['categorie']}'),
                fkCell(fcfa(vue[i]['montant'], unite: false), gras: true),
                fkCell('${vue[i]['reference']}'),
                fkCell('${vue[i]['description']}'),
                IconButton(
                  tooltip: 'Détail',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.visibility_outlined, color: fkBleuVif),
                  onPressed: () => _detail(vue[i]),
                ),
              ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 6, children: [
            Text(tous.isEmpty ? 'Aucune entrée' : 'Affichage de ${debut + 1} à ${debut + vue.length} sur ${tous.length} opérations', style: const TextStyle(fontSize: 12.5, color: finTexte)),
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

  // ── Opérations récentes + actions rapides ───────────────────
  Widget _panneauRecentes() {
    final l = _operations.take(3).toList();
    return FkPanneau(
      titre: 'Opérations récentes',
      icone: Icons.history_rounded,
      child: l.isEmpty
          ? const Text('Aucune opération.', style: TextStyle(color: finGris))
          : Column(children: [
              for (final o in l)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Icon(o['type'] == 'recette' ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, color: o['type'] == 'recette' ? finVert : finRouge, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${o['type'] == 'recette' ? '+' : '-'}${fcfa(o['montant'])}', style: TextStyle(fontWeight: FontWeight.w800, color: o['type'] == 'recette' ? finVert : finRouge)),
                        Text('${_jour(o['date'])} • ${o['categorie']}', style: const TextStyle(fontSize: 12, color: finGris)),
                      ]),
                    ),
                  ]),
                ),
            ]),
    );
  }

  Widget _panneauActions() {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: fkBordure)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: const BoxDecoration(color: Color(0xFFFFEBA8), borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
          child: const Row(children: [
            Icon(Icons.bolt_rounded, color: fkMarine),
            SizedBox(width: 8),
            Text('Actions rapides', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: fkMarine)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Row(children: [
              Expanded(child: FkTuile(icone: Icons.print_rounded, libelle: 'Imprimer le journal', onTap: _imprimer)),
              const SizedBox(width: 10),
              Expanded(child: FkTuile(icone: Icons.table_chart_rounded, libelle: 'Exporter Excel', couleur: finVert, onTap: _copierCsv)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: FkTuile(icone: Icons.picture_as_pdf_rounded, libelle: 'Exporter PDF', couleur: finRouge, onTap: _partagerPdf)),
              const SizedBox(width: 10),
              Expanded(child: FkTuile(icone: Icons.lock_clock_rounded, libelle: 'Encaissement et clôture', onTap: FinDroits.peut('caisse') ? _ouvrirEncaissement : null)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Courbes cumulées des recettes (bleu) et des dépenses (orange).
class _PeintreCourbes extends CustomPainter {
  final List<double> rec;
  final List<double> dep;
  final List<String> labels;
  final String Function(num) court;
  _PeintreCourbes(this.rec, this.dep, this.labels, this.court);

  num _plafond(double max) {
    if (max <= 0) return 1000;
    var pas = 1.0;
    while (pas * 10 < max) {
      pas *= 10;
    }
    for (final m in [1, 2, 2.5, 5, 10]) {
      if (pas * m >= max) return pas * m;
    }
    return pas * 10;
  }

  void _texte(Canvas c, String t, Offset o, {bool droite = false, bool centre = false}) {
    final tp = TextPainter(text: TextSpan(text: t, style: const TextStyle(fontSize: 10.5, color: Color(0xFF475569))), textDirection: TextDirection.ltr)..layout();
    var x = o.dx;
    if (droite) x -= tp.width;
    if (centre) x -= tp.width / 2;
    tp.paint(c, Offset(x, o.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const gauche = 46.0, bas = 24.0, haut = 6.0;
    final w = size.width - gauche - 8;
    final h = size.height - bas - haut;
    var max = 0.0;
    for (final v in [...rec, ...dep]) {
      if (v > max) max = v;
    }
    final top = _plafond(max).toDouble();
    final grille = Paint()..color = const Color(0xFFE3EAF4)..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = haut + h - h * i / 4;
      canvas.drawLine(Offset(gauche, y), Offset(gauche + w, y), grille);
      _texte(canvas, i == 0 ? '0' : court(top * i / 4), Offset(gauche - 6, y), droite: true);
    }
    final n = rec.length;
    double px(int i) => gauche + (n == 1 ? w / 2 : w * i / (n - 1));
    double py(double v) => haut + h - (v / top) * h;
    for (var i = 0; i < n; i++) {
      _texte(canvas, labels[i], Offset(px(i), size.height - 8), centre: true);
    }
    void courbe(List<double> v, Color c) {
      final chemin = Path()..moveTo(px(0), py(v[0]));
      for (var i = 1; i < n; i++) {
        chemin.lineTo(px(i), py(v[i]));
      }
      final aire = Path.from(chemin)..lineTo(px(n - 1), haut + h)..lineTo(px(0), haut + h)..close();
      canvas.drawPath(aire, Paint()..color = c.withValues(alpha: 0.10));
      canvas.drawPath(chemin, Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round);
      for (var i = 0; i < n; i++) {
        canvas.drawCircle(Offset(px(i), py(v[i])), 4, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(px(i), py(v[i])), 4, Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = 2);
      }
    }

    courbe(dep, const Color(0xFFF59E0B));
    courbe(rec, fkBleuVif);
  }

  @override
  bool shouldRepaint(covariant _PeintreCourbes old) => old.rec != rec || old.dep != dep;
}
