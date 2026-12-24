// lib/admin/finance_inscriptions_page.dart
// « Inscriptions & Réinscriptions » : trois onglets (Nouvelle inscription, Réinscription,
// Liste des inscriptions), cartes de chiffres, inscriptions récentes, tarification,
// répartition et actions rapides — d'après la maquette.
//
// Règle : un nouvel étudiant est inscrit ET son premier paiement est encaissé en même temps
// (au minimum les frais d'inscription de la grille ; dérogation réservée au Responsable Finance).
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../config/etablissement_config.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';

class FinanceInscriptionsPage extends StatefulWidget {
  final String? annee;
  final List<String> annees;
  final VoidCallback? onGrille;
  const FinanceInscriptionsPage({super.key, required this.annee, this.annees = const [], this.onGrille});

  @override
  State<FinanceInscriptionsPage> createState() => _FinanceInscriptionsPageState();
}

class _FinanceInscriptionsPageState extends State<FinanceInscriptionsPage> {
  static const _niveaux = ['Licence 1', 'Licence 2', 'Licence 3', 'Master 1', 'Master 2'];

  int _onglet = 0;
  bool _charge = true;
  String? _erreur;
  Map<String, dynamic> _resume = {};

  // Nouvelle inscription
  List<Map<String, dynamic>> _filieres = [];
  Map<String, dynamic>? _fiche;
  Map<String, dynamic>? _filiere;
  String? _niveau;
  String? _anneeForm;
  num _fraisInsc = 0;
  num _fraisSco = 0;
  String _mode = 'especes';
  final _montant = TextEditingController();
  final _reference = TextEditingController();
  final _observation = TextEditingController();
  final _motif = TextEditingController();
  bool _derogation = false;
  bool _envoi = false;
  String? _msgErreur;
  // Affecté de l'État (nouvelle inscription)
  bool _affecte = false;
  final _quitNum = TextEditingController();
  DateTime? _quitDate;

  // Réinscription
  List<Map<String, dynamic>> _reins = [];
  Map<String, dynamic>? _reinsChoisie;
  String _modeR = 'especes';
  final _montantR = TextEditingController();
  final _referenceR = TextEditingController();
  final _observationR = TextEditingController();
  final _motifR = TextEditingController();
  bool _derogationR = false;
  bool _envoiR = false;
  String? _msgErreurR;
  // Affecté de l'État (réinscription)
  bool _affecteR = false;
  final _quitNumR = TextEditingController();
  DateTime? _quitDateR;

  // Liste
  List<Map<String, dynamic>> _liste = [];
  String _filtreType = '';
  String _filtreFiliere = '';
  String _filtreNiveau = '';
  final _recherche = TextEditingController();

  @override
  void initState() {
    super.initState();
    _anneeForm = widget.annee;
    _tout();
  }

  @override
  void didUpdateWidget(covariant FinanceInscriptionsPage old) {
    super.didUpdateWidget(old);
    if (old.annee != widget.annee) {
      _anneeForm = widget.annee;
      _tout();
    }
  }

  @override
  void dispose() {
    for (final c in [_montant, _reference, _observation, _motif, _montantR, _referenceR, _observationR, _motifR, _recherche, _quitNum, _quitNumR]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _tout() async {
    setState(() {
      _charge = true;
      _erreur = null;
    });
    final r = await Future.wait([
      FinanceService.inscriptionsResume(widget.annee),
      FinanceService.optionsInscription(),
      FinanceService.reinscriptions(),
      FinanceService.inscriptions(annee: widget.annee),
    ]);
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (r[0]['success'] == true) {
        _resume = Map<String, dynamic>.from(r[0]);
      } else {
        _erreur = '${r[0]['message'] ?? 'Chargement impossible.'}';
      }
      if (r[1]['success'] == true) {
        _filieres = ((r[1]['filieres'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _anneeForm ??= '${r[1]['annee']}';
      }
      if (r[2]['success'] == true) {
        _reins = ((r[2]['liste'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      if (r[3]['success'] == true) {
        _liste = ((r[3]['liste'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    });
  }

  Future<void> _chargerListe() async {
    final r = await FinanceService.inscriptions(annee: widget.annee, type: _filtreType, q: _recherche.text.trim());
    if (!mounted) return;
    if (r['success'] == true) {
      setState(() => _liste = ((r['liste'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList());
    }
  }

  // ── Utilitaires ─────────────────────────────────────────────
  Map<String, dynamic> get _kpis => Map<String, dynamic>.from((_resume['kpis'] as Map?) ?? {});
  List<Map<String, dynamic>> _liste_(String cle) =>
      ((_resume[cle] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  String _nomComplet(Map<String, dynamic> e) => '${e['nom'] ?? ''} ${e['prenoms'] ?? ''}'.trim();
  Widget _deux(Widget a, Widget b) => LayoutBuilder(builder: (_, w) {
        if (w.maxWidth < 460) return Column(children: [a, const SizedBox(height: 12), b]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);
      });

  Widget _colonnes(Widget gauche, Widget droite, {int g = 5, int d = 6}) => LayoutBuilder(builder: (_, c) {
        if (c.maxWidth < 980) return Column(children: [gauche, const SizedBox(height: 14), droite]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: g, child: gauche),
          const SizedBox(width: 14),
          Expanded(flex: d, child: droite),
        ]);
      });

  void _snack(String t, {bool erreur = false}) => finMessage(context, t, erreur: erreur);

  // ── Affecté de l'État : quittance Campus Faso ───────────────
  String _dateFrCourte(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String? _verifierQuittance(TextEditingController num_, DateTime? date) {
    if (num_.text.trim().length < 3) return 'Saisis le numéro de la quittance Campus Faso.';
    if (date == null) return 'Indique la date de la quittance Campus Faso.';
    return null;
  }

  Widget _blocAffecte({
    required bool actif,
    required ValueChanged<bool> onActif,
    required TextEditingController numero,
    required DateTime? date,
    required ValueChanged<DateTime> onDate,
  }) {
    final droit = FinDroits.peut('remises');
    if (!droit && !actif) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text("Affecté de l'État", style: TextStyle(fontWeight: FontWeight.w800)),
        subtitle: const Text("Aucun frais à payer. La quittance Campus Faso de l'année est exigée."),
        value: actif,
        onChanged: droit ? onActif : null,
      ),
      if (actif) ...[
        const SizedBox(height: 4),
        _deux(
          FkChamp(libelle: 'N° de la quittance Campus Faso', requis: true, controller: numero),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const FkLibelle('Date de la quittance', requis: true),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: date ?? DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                );
                if (d != null) onDate(d);
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
                child: Row(children: [
                  Expanded(
                    child: Text(date == null ? 'Choisir la date…' : _dateFrCourte(date),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: date == null ? finGris : finTexte)),
                  ),
                  const Icon(Icons.calendar_today_rounded, size: 18, color: fkBleuVif),
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        const FkInfo("L'étudiant n'a plus d'impayé ni de relance. Une nouvelle quittance Campus Faso sera demandée chaque année, à sa réinscription."),
      ],
    ]);
  }

  // ── Fiche du nouvel étudiant ────────────────────────────────
  Future<void> _ouvrirFiche() async {
    final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _FicheEtudiant(initial: _fiche));
    if (r != null && mounted) setState(() => _fiche = r);
  }

  Future<void> _majFrais() async {
    if (_filiere == null || _niveau == null) return;
    final r = await FinanceService.fraisInscription('${_filiere!['id']}', _niveau, annee: _anneeForm);
    if (!mounted) return;
    setState(() {
      _fraisInsc = r['success'] == true ? finNum(r['inscription']) : 0;
      _fraisSco = r['success'] == true ? finNum(r['scolarite']) : 0;
      if (_fraisInsc > 0) _montant.text = '${_fraisInsc.round()}';
    });
  }

  String? _verifierNouvelle() {
    if (_fiche == null) return "Renseigne la fiche de l'étudiant.";
    if (_filiere == null) return 'Choisis la filière.';
    if (_niveau == null) return 'Choisis le niveau.';
    if (_affecte) return _verifierQuittance(_quitNum, _quitDate);
    final m = num.tryParse(_montant.text.trim()) ?? 0;
    if (['virement', 'cheque'].contains(_mode) && m > 0 && _reference.text.trim().isEmpty) {
      return _mode == 'cheque' ? 'Le numéro du chèque est obligatoire.' : 'La référence du virement est obligatoire.';
    }
    if (m < _fraisInsc) {
      if (!_derogation) return "Les frais d'inscription (${fcfa(_fraisInsc)}) doivent être payés.";
      if (_motif.text.trim().isEmpty) return 'Indique le motif de la dérogation.';
    }
    return null;
  }

  Future<void> _enregistrerNouvelle() async {
    if (_fiche == null) {
      await _ouvrirFiche();
      if (_fiche == null) return;
    }
    final e = _verifierNouvelle();
    if (e != null) {
      setState(() => _msgErreur = e);
      return;
    }
    final m = _affecte ? 0 : (num.tryParse(_montant.text.trim()) ?? 0);
    final ok = await finConfirmer(
      context,
      "Enregistrer l'inscription",
      _affecte
          ? "${_nomComplet(_fiche!).toUpperCase()}\n${_filiere!['nom']} · $_niveau\nAffecté de l'État : aucun frais.\nQuittance Campus Faso n° ${_quitNum.text.trim()} du ${_dateFrCourte(_quitDate!)}"
          : '${_nomComplet(_fiche!).toUpperCase()}\n${_filiere!['nom']} · $_niveau\nPremier paiement : ${fcfa(m)}${m < _fraisInsc ? "\n(Dérogation sur les frais d'inscription)" : ''}',
      oui: _affecte ? "Inscrire l'affecté" : 'Inscrire et encaisser',
    );
    if (!ok || !mounted) return;
    setState(() {
      _envoi = true;
      _msgErreur = null;
    });
    final annee = _anneeForm ?? widget.annee ?? '${DateTime.now().year}';
    final r = await FinanceService.inscrireAvecPaiement(
      {
        ..._fiche!,
        'filiere': '${_filiere!['nom']}',
        'niveau': _niveau,
        'anneeEntree': int.tryParse(annee.split(RegExp(r'\D+')).first),
      },
      {
        'montant': m,
        'mode': _mode,
        'reference': _reference.text.trim(),
        'annee': annee,
        'note': _observation.text.trim(),
        'derogation': !_affecte && _derogation && m < _fraisInsc,
        'motif_derogation': _motif.text.trim(),
      },
      affectation: _affecte ? {'affecte': true, 'quittance': {'numero': _quitNum.text.trim(), 'date': dateIso(_quitDate!)}} : null,
    );
    if (!mounted) return;
    setState(() => _envoi = false);
    if (r['success'] != true) {
      setState(() => _msgErreur = '${r['message'] ?? 'Inscription impossible.'}');
      return;
    }
    await _succes(
      titre: 'Étudiant inscrit',
      lignes: [
        'Matricule : ${r['matricule']}',
        if (r['affecte'] == true) "Affecté de l'État : quittance Campus Faso enregistrée, aucun frais."
        else 'Montant encaissé : ${fcfa(r['montant_paye'])}',
        if (r['numero_recu'] != null) 'Reçu n° ${r['numero_recu']}',
        if (r['derogation'] == true) "Dérogation sur les frais d'inscription enregistrée.",
        "L'étudiant reçoit son matricule pour activer son compte.",
      ],
    );
    if (!mounted) return;
    setState(() {
      _fiche = null;
      _filiere = null;
      _niveau = null;
      _fraisInsc = 0;
      _fraisSco = 0;
      _derogation = false;
      _affecte = false;
      _quitDate = null;
      _mode = 'especes';
      for (final c in [_montant, _reference, _observation, _motif, _quitNum]) {
        c.clear();
      }
    });
    _tout();
  }

  Future<void> _succes({required String titre, required List<String> lignes}) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(children: [
          const Icon(Icons.check_circle_rounded, color: finVert),
          const SizedBox(width: 8),
          Expanded(child: Text(titre)),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final l in lignes) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(l)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  // ── Réinscription ───────────────────────────────────────────
  Future<void> _choisirReins() async {
    final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _ChoixReinscription(liste: _reins));
    if (r == null || !mounted) return;
    _selectionnerReins(r);
  }

  Future<void> _horsListe() async {
    final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _DialogHorsListe());
    if (r == null || !mounted) return;
    _selectionnerReins(r);
    await _tout();
  }

  void _selectionnerReins(Map<String, dynamic> r) {
    setState(() {
      _reinsChoisie = r;
      _derogationR = false;
      _msgErreurR = null;
      _affecteR = r['affecte'] == true;
      _quitNumR.clear();
      _quitDateR = null;
      final prevu = r['montant_prevu'];
      _montantR.text = prevu == null ? '' : '${finNum(prevu).round()}';
      _onglet = 1;
    });
  }

  Future<void> _enregistrerReins() async {
    final r = _reinsChoisie;
    if (r == null) {
      await _choisirReins();
      return;
    }
    final prevu = finNum(r['montant_prevu']);
    final m = _affecteR ? 0 : (num.tryParse(_montantR.text.trim()) ?? 0);
    String? e;
    if (_affecteR) {
      e = _verifierQuittance(_quitNumR, _quitDateR);
    } else if (['virement', 'cheque'].contains(_modeR) && m > 0 && _referenceR.text.trim().isEmpty) {
      e = _modeR == 'cheque' ? 'Le numéro du chèque est obligatoire.' : 'La référence du virement est obligatoire.';
    } else if (m < prevu) {
      if (!_derogationR) {
        e = 'Les frais de réinscription (${fcfa(prevu)}) doivent être payés.';
      } else if (_motifR.text.trim().isEmpty) {
        e = 'Indique le motif de la dérogation.';
      }
    }
    if (e != null) {
      setState(() => _msgErreurR = e);
      return;
    }
    final ok = await finConfirmer(
      context,
      'Valider la réinscription',
      _affecteR
          ? "${_nomComplet(r).toUpperCase()}\n${r['niveau_precedent'] ?? '?'} → ${r['niveau_cible']}\nAffecté de l'État : aucun frais.\nQuittance Campus Faso n° ${_quitNumR.text.trim()} du ${_dateFrCourte(_quitDateR!)}"
          : '${_nomComplet(r).toUpperCase()}\n${r['niveau_precedent'] ?? '?'} → ${r['niveau_cible']}\nMontant encaissé : ${fcfa(m)}',
      oui: _affecteR ? 'Valider la réinscription' : 'Valider et encaisser',
    );
    if (!ok || !mounted) return;
    setState(() {
      _envoiR = true;
      _msgErreurR = null;
    });
    final res = await FinanceService.validerReinscription(r['id'], {
      'montant': m,
      'mode': _modeR,
      'reference': _referenceR.text.trim(),
      'annee': widget.annee,
      'note': _observationR.text.trim(),
      'derogation': !_affecteR && _derogationR && m < prevu,
      'motif_derogation': _motifR.text.trim(),
      if (_affecteR) ...{'affecte': true, 'quittance_numero': _quitNumR.text.trim(), 'quittance_date': dateIso(_quitDateR!)},
    });
    if (!mounted) return;
    setState(() => _envoiR = false);
    if (res['success'] != true) {
      setState(() => _msgErreurR = '${res['message'] ?? 'Validation impossible.'}');
      return;
    }
    await _succes(titre: 'Réinscription validée', lignes: [
      '${res['message'] ?? ''}',
      if (res['quittance'] != null) 'Quittance Campus Faso n° ${res['quittance']} enregistrée. Aucun frais.'
      else 'Montant encaissé : ${fcfa(res['montant_paye'])}',
      if (res['numero_recu'] != null) 'Reçu n° ${res['numero_recu']}',
    ]);
    if (!mounted) return;
    setState(() {
      _reinsChoisie = null;
      _derogationR = false;
      _affecteR = false;
      _quitDateR = null;
      for (final c in [_montantR, _referenceR, _observationR, _motifR, _quitNumR]) {
        c.clear();
      }
    });
    _tout();
  }

  Future<void> _refuserReins(Map<String, dynamic> r) async {
    final motif = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Refuser la demande'),
        content: SizedBox(
          width: 420,
          child: TextField(controller: motif, autofocus: true, maxLines: 3, decoration: finChamp("Motif (vu par l'étudiant)")),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Refuser')),
        ],
      ),
    );
    final texte = motif.text.trim();
    motif.dispose();
    if (ok != true || !mounted) return;
    final res = await FinanceService.refuserReinscription(r['id'], texte);
    if (!mounted) return;
    _snack('${res['message'] ?? (res['success'] == true ? 'Demande refusée.' : 'Erreur.')}', erreur: res['success'] != true);
    if (res['success'] == true) {
      if (_reinsChoisie != null && '${_reinsChoisie!['id']}' == '${r['id']}') _reinsChoisie = null;
      _tout();
    }
  }

  // ── Interface ───────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_charge) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 30),
      children: [
        FkEntete(
          icone: Icons.groups_rounded,
          titre: 'Inscriptions & Réinscriptions',
          sousTitre: 'Gérez les inscriptions des nouveaux étudiants et les réinscriptions.',
          libelleBouton: 'Nouvelle inscription',
          onBouton: () => setState(() => _onglet = 0),
        ),
        const SizedBox(height: 16),
        if (_erreur != null)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_erreur!, style: const TextStyle(color: finRouge))),
        _kpiRangee(),
        const SizedBox(height: 16),
        _ongletsBarre(),
        const SizedBox(height: 14),
        if (_onglet == 0) ..._vueNouvelle(),
        if (_onglet == 1) ..._vueReins(),
        if (_onglet == 2) ..._vueListe(),
      ],
    );
  }

  Widget _kpiRangee() {
    final k = _kpis;
    final taux = k['taux'] == null ? null : finNum(k['taux']);
    return FkRangeeKpi(cartes: [
      FkKpi(
        icone: Icons.person_add_alt_1_rounded,
        couleur: fkBleuVif,
        fond: const Color(0xFFE3EEFF),
        titre: 'Nouveaux inscrits',
        valeur: '${finNum(k['nouveaux']).round()}',
        note: 'Cette année',
      ),
      FkKpi(
        icone: Icons.autorenew_rounded,
        couleur: const Color(0xFF16A34A),
        fond: const Color(0xFFE1F6EA),
        titre: 'Réinscriptions',
        valeur: '${finNum(k['reinscriptions']).round()}',
        note: 'Validées cette année',
      ),
      FkKpi(
        icone: Icons.account_balance_wallet_rounded,
        couleur: const Color(0xFFF59E0B),
        fond: const Color(0xFFFFF1DA),
        titre: 'Frais encaissés',
        valeur: fcfa(k['encaisse']),
        note: taux == null ? null : 'Taux : ${taux.round()}%',
        progression: taux == null ? null : taux / 100,
      ),
      FkKpi(
        icone: Icons.schedule_rounded,
        couleur: const Color(0xFF6D4AFF),
        fond: const Color(0xFFEDE6FF),
        titre: 'En attente de paiement',
        valeur: '${finNum(k['attente']).round()}',
        note: 'Inscriptions / réinscriptions',
      ),
    ]);
  }

  Widget _ongletsBarre() {
    Widget onglet(int i, IconData ic, String t) {
      final actif = _onglet == i;
      return Material(
        color: actif ? fkBleuVif : Colors.white,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _onglet = i),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: actif ? fkBleuVif : fkBordure)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(ic, size: 18, color: actif ? Colors.white : fkMarine),
              const SizedBox(width: 8),
              Text(t, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: actif ? Colors.white : fkMarine)),
            ]),
          ),
        ),
      );
    }

    return Wrap(spacing: 8, runSpacing: 8, children: [
      onglet(0, Icons.edit_rounded, 'Nouvelle inscription'),
      onglet(1, Icons.sync_rounded, 'Réinscription'),
      onglet(2, Icons.view_list_rounded, 'Liste des inscriptions'),
    ]);
  }

  // ── Onglet 1 : Nouvelle inscription ─────────────────────────
  List<Widget> _vueNouvelle() {
    return [
      _colonnes(_formNouvelle(), _recentesEtInfo()),
      const SizedBox(height: 14),
      _basDePage(),
    ];
  }

  Widget _champEtudiant() {
    final f = _fiche;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const FkLibelle('Étudiant', requis: true),
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: _ouvrirFiche,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
          child: Row(children: [
            Expanded(
              child: Text(f == null ? "Saisir la fiche du nouvel étudiant…" : _nomComplet(f),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: f == null ? finGris : finTexte)),
            ),
            Icon(f == null ? Icons.person_add_alt_1_rounded : Icons.edit_rounded, size: 20, color: fkBleuVif),
          ]),
        ),
      ),
    ]);
  }

  Widget _formNouvelle() {
    final m = num.tryParse(_montant.text.trim()) ?? 0;
    final sous = _fraisInsc > 0 && m < _fraisInsc;
    final annees = widget.annees.isEmpty ? [if (widget.annee != null) widget.annee!] : widget.annees;
    return FkPanneau(
      titre: "Inscription d'un nouvel étudiant",
      icone: Icons.group_add_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _deux(
          _champEtudiant(),
          FkSelect<Map<String, dynamic>>(
            libelle: 'Filière',
            requis: true,
            valeur: _filiere,
            options: _filieres,
            texte: (f) => '${f['nom']}',
            onChange: (f) {
              setState(() => _filiere = f);
              _majFrais();
            },
          ),
        ),
        const SizedBox(height: 12),
        _deux(
          FkSelect<String>(
            libelle: 'Niveau',
            requis: true,
            valeur: _niveau,
            options: _niveaux,
            texte: (v) => v,
            onChange: (v) {
              setState(() => _niveau = v);
              _majFrais();
            },
          ),
          FkSelect<String>(
            libelle: 'Année académique',
            requis: true,
            valeur: _anneeForm,
            options: annees,
            texte: (v) => v,
            onChange: (v) {
              setState(() => _anneeForm = v);
              _majFrais();
            },
          ),
        ),
        const SizedBox(height: 12),
        _deux(
          FkChamp(libelle: "Frais d'inscription", valeur: _fraisInsc > 0 ? fcfa(_fraisInsc) : '—'),
          FkChamp(libelle: 'Frais de scolarité', valeur: _fraisSco > 0 ? fcfa(_fraisSco) : '—'),
        ),
        const SizedBox(height: 12),
        _blocAffecte(
          actif: _affecte,
          onActif: (v) => setState(() => _affecte = v),
          numero: _quitNum,
          date: _quitDate,
          onDate: (d) => setState(() => _quitDate = d),
        ),
        if (!_affecte) ...[
        _deux(
          FkSelect<String>(
            libelle: 'Mode de paiement',
            requis: true,
            valeur: _mode,
            options: FinParams.modes(kModes.keys),
            texte: (v) => kModes[v] ?? v,
            icone: Icons.account_balance_wallet_rounded,
            onChange: (v) => setState(() => _mode = v),
          ),
          FkChamp(libelle: 'Montant versé', requis: true, controller: _montant, type: TextInputType.number, suffixe: 'FCFA', onChanged: (_) => setState(() {})),
        ),
        if (['virement', 'cheque'].contains(_mode)) ...[
          const SizedBox(height: 12),
          FkChamp(libelle: _mode == 'cheque' ? 'Numéro du chèque' : 'Référence du virement', requis: true, controller: _reference),
        ],
        if (_fraisInsc > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text("Minimum à payer : ${fcfa(_fraisInsc)} (frais d'inscription)", style: const TextStyle(fontSize: 12, color: finGris)),
          ),
        if (sous || _derogation) ...[
          const SizedBox(height: 8),
          if (FinDroits.peut('remises'))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text("Accorder une dérogation sur les frais d'inscription", style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Bourse ou cas particulier'),
              value: _derogation,
              onChanged: (v) => setState(() => _derogation = v),
            )
          else
            const Text("Seul le Responsable Finance peut accorder une dérogation.", style: TextStyle(color: finOrange, fontSize: 13)),
          if (_derogation) FkChamp(libelle: 'Motif de la dérogation', requis: true, controller: _motif),
        ],
        ],
        const SizedBox(height: 12),
        FkChamp(libelle: 'Observation (optionnel)', controller: _observation, lignes: 2, indice: 'Ajouter une remarque…'),
        if (_msgErreur != null) ...[
          const SizedBox(height: 10),
          Text(_msgErreur!, style: const TextStyle(color: finRouge, fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _envoi ? null : _enregistrerNouvelle,
            icon: _envoi
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_rounded),
            label: Text(_envoi ? 'Enregistrement…' : "Enregistrer l'inscription", style: const TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16)),
          ),
        ),
      ]),
    );
  }

  Widget _recentesEtInfo() {
    final rec = _liste_('recentes');
    return Column(children: [
      FkPanneau(
        titre: 'Inscriptions récentes',
        icone: Icons.inbox_rounded,
        padding: EdgeInsets.zero,
        action: InkWell(
          onTap: () => setState(() => _onglet = 2),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Voir tout', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            SizedBox(width: 4),
            Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
          ]),
        ),
        child: _tableInscriptions(rec, vide: 'Aucune inscription pour le moment.'),
      ),
      const SizedBox(height: 12),
      const FkInfo("Les frais d'inscription sont obligatoires pour tous les nouveaux étudiants.\nLes frais de réinscription s'appliquent aux étudiants déjà inscrits l'année précédente."),
    ]);
  }

  Widget _tableInscriptions(List<Map<String, dynamic>> l, {required String vide}) {
    return FkTableau(
      colonnes: const ['#', 'Étudiant', 'Filière / Niveau', 'Type', 'Montant', 'Date', 'Statut'],
      poids: const [1, 4, 4, 3, 3, 3, 3],
      largeurMin: 640,
      vide: vide,
      lignes: [
        for (var i = 0; i < l.length; i++)
          [
            fkCell('${i + 1}'),
            fkCell(_nomComplet(l[i]).toUpperCase(), gras: true),
            fkCell('${l[i]['filiere_nom'] ?? ''}${l[i]['niveau'] == null ? '' : ' / ${l[i]['niveau']}'}'),
            fkCell(l[i]['type'] == 'reinscription' ? 'Réinscription' : 'Nouvelle'),
            fkCell(l[i]['quittance'] != null ? "Affecté · quittance ${l[i]['quittance']}" : fcfa(l[i]['montant_verse'])),
            fkCell(dateFr(l[i]['created_at'])),
            l[i]['statut'] == 'payee' ? FkEtiquette.vert(l[i]['quittance'] != null ? 'Quittance' : 'Payée') : FkEtiquette.orange('En attente'),
          ],
      ],
    );
  }

  Widget _basDePage() {
    final tarif = _liste_('tarification');
    final rep = Map<String, dynamic>.from((_resume['repartition'] as Map?) ?? {});
    final n = finNum(rep['nouveaux']).toDouble();
    final r = finNum(rep['reinscriptions']).toDouble();
    final total = n + r;
    final pn = total > 0 ? (n / total * 100).round() : 0;
    final pr = total > 0 ? 100 - pn : 0;

    final tarification = FkPanneau(
      titre: 'Tarification actuelle',
      icone: Icons.calculate_rounded,
      padding: EdgeInsets.zero,
      child: Column(children: [
        FkTableau(
          colonnes: const ['Filière', 'Niveau', 'Inscription', 'Scolarité (Total)', 'Tranches'],
          poids: const [4, 3, 3, 4, 2],
          largeurMin: 480,
          vide: 'Aucun tarif défini pour cette année.',
          lignes: [
            for (final t in tarif)
              [fkCell('${t['filiere']}'), fkCell('${t['niveau']}'), fkCell(fcfa(t['inscription'])), fkCell(fcfa(t['scolarite'])), fkCell('${t['tranches']}')],
          ],
        ),
        if (widget.onGrille != null && (FinDroits.peut('grille') || FinDroits.peut('grille_lecture')))
          Padding(
            padding: const EdgeInsets.all(12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: widget.onGrille,
                icon: const Icon(Icons.settings_rounded, size: 18),
                label: const Text('Gérer les tarifs', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ),
      ]),
    );

    final repartition = FkPanneau(
      titre: 'Répartition des inscriptions',
      icone: Icons.pie_chart_rounded,
      child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 18, runSpacing: 12, children: [
        FkAnneau(
          valeurs: [n, r],
          couleurs: const [fkBleuVif, finJaune],
          centre: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${total.round()}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: finTexte)),
            const Text('Total', style: TextStyle(color: finGris, fontSize: 12)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          _legende(fkBleuVif, 'Nouveaux ($pn%)'),
          const SizedBox(height: 8),
          _legende(finJaune, 'Réinscriptions ($pr%)'),
        ]),
      ]),
    );

    final actions = FkPanneau(
      titre: 'Actions rapides',
      icone: Icons.bolt_rounded,
      child: LayoutBuilder(builder: (_, c) {
        final larg = (c.maxWidth - 10) / 2;
        Widget t(IconData i, String l, VoidCallback f) => SizedBox(width: larg, child: FkTuile(icone: i, libelle: l, onTap: f));
        void bientot() => _snack('Disponible prochainement.');
        return Wrap(spacing: 10, runSpacing: 10, children: [
          t(Icons.print_rounded, 'Imprimer les listes', bientot),
          t(Icons.upload_rounded, 'Importer une liste', bientot),
          t(Icons.description_rounded, "Rapport d'inscription", bientot),
          t(Icons.notifications_active_rounded, 'Notifier les étudiants', bientot),
        ]);
      }),
    );

    return LayoutBuilder(builder: (_, c) {
      if (c.maxWidth < 980) {
        return Column(children: [tarification, const SizedBox(height: 14), repartition, const SizedBox(height: 14), actions]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 5, child: tarification),
        const SizedBox(width: 14),
        Expanded(flex: 4, child: repartition),
        const SizedBox(width: 14),
        Expanded(flex: 4, child: actions),
      ]);
    });
  }

  Widget _legende(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text(t, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: finTexte)),
      ]);

  // ── Onglet 2 : Réinscription ────────────────────────────────
  List<Widget> _vueReins() {
    return [
      _colonnes(_formReins(), _reinsEnAttente()),
    ];
  }

  Widget _formReins() {
    final r = _reinsChoisie;
    final prevu = r == null ? 0 : finNum(r['montant_prevu']);
    final m = num.tryParse(_montantR.text.trim()) ?? 0;
    final sous = r != null && prevu > 0 && m < prevu;
    return FkPanneau(
      titre: "Réinscription d'un étudiant",
      icone: Icons.sync_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const FkLibelle('Étudiant', requis: true),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _choisirReins,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
              child: Row(children: [
                Expanded(
                  child: Text(r == null ? 'Rechercher un étudiant à réinscrire…' : '${_nomComplet(r)} · ${r['matricule']}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: r == null ? finGris : finTexte)),
                ),
                const Icon(Icons.search_rounded, size: 20, color: fkBleuVif),
              ]),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _horsListe,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Étudiant hors liste', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        _deux(
          FkChamp(libelle: 'Filière', valeur: r == null ? '—' : '${r['filiere_nom'] ?? '—'}'),
          FkChamp(
            libelle: 'Niveau',
            valeur: r == null ? '—' : '${r['niveau_precedent'] ?? '?'} → ${r['niveau_cible']}${'${r['decision_precedente']}' == 'redoublant' ? ' (redoublement)' : ''}',
          ),
        ),
        const SizedBox(height: 12),
        _deux(
          FkChamp(libelle: 'Frais de réinscription', valeur: r == null ? '—' : (_affecteR ? "Aucun (affecté de l'État)" : (prevu > 0 ? fcfa(prevu) : 'Non défini'))),
          _affecteR
              ? const SizedBox.shrink()
              : FkSelect<String>(
                  libelle: 'Mode de paiement',
                  requis: true,
                  valeur: _modeR,
                  options: FinParams.modes(kModes.keys),
                  texte: (v) => kModes[v] ?? v,
                  icone: Icons.account_balance_wallet_rounded,
                  onChange: (v) => setState(() => _modeR = v),
                ),
        ),
        const SizedBox(height: 12),
        if (r != null)
          _blocAffecte(
            actif: _affecteR,
            onActif: (v) => setState(() => _affecteR = v),
            numero: _quitNumR,
            date: _quitDateR,
            onDate: (d) => setState(() => _quitDateR = d),
          ),
        if (!_affecteR) ...[
        FkChamp(libelle: 'Montant versé', requis: true, controller: _montantR, type: TextInputType.number, suffixe: 'FCFA', onChanged: (_) => setState(() {})),
        if (['virement', 'cheque'].contains(_modeR)) ...[
          const SizedBox(height: 12),
          FkChamp(libelle: _modeR == 'cheque' ? 'Numéro du chèque' : 'Référence du virement', requis: true, controller: _referenceR),
        ],
        if (sous || _derogationR) ...[
          const SizedBox(height: 8),
          if (FinDroits.peut('remises'))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Accorder une dérogation sur les frais de réinscription', style: TextStyle(fontWeight: FontWeight.w700)),
              value: _derogationR,
              onChanged: (v) => setState(() => _derogationR = v),
            )
          else
            const Text('Seul le Responsable Finance peut accorder une dérogation.', style: TextStyle(color: finOrange, fontSize: 13)),
          if (_derogationR) FkChamp(libelle: 'Motif de la dérogation', requis: true, controller: _motifR),
        ],
        ],
        const SizedBox(height: 12),
        FkChamp(libelle: 'Observation (optionnel)', controller: _observationR, lignes: 2, indice: 'Ajouter une remarque…'),
        if (_msgErreurR != null) ...[
          const SizedBox(height: 10),
          Text(_msgErreurR!, style: const TextStyle(color: finRouge, fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _envoiR ? null : _enregistrerReins,
            icon: _envoiR
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_rounded),
            label: Text(_envoiR ? 'Validation…' : 'Enregistrer la réinscription', style: const TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16)),
          ),
        ),
      ]),
    );
  }

  Widget _reinsEnAttente() {
    return Column(children: [
      FkPanneau(
        titre: 'Réinscriptions en attente',
        icone: Icons.pending_actions_rounded,
        padding: EdgeInsets.zero,
        child: FkTableau(
          colonnes: const ['#', 'Étudiant', 'Niveau', 'Frais', 'Statut', ''],
          poids: const [1, 4, 4, 3, 3, 4],
          largeurMin: 620,
          vide: "Aucune réinscription en attente.",
          lignes: [
            for (var i = 0; i < _reins.length; i++)
              [
                fkCell('${i + 1}'),
                fkCell(_nomComplet(_reins[i]).toUpperCase(), gras: true),
                fkCell('${_reins[i]['niveau_precedent'] ?? '?'} → ${_reins[i]['niveau_cible']}'),
                fkCell(_reins[i]['montant_prevu'] == null ? '—' : fcfa(_reins[i]['montant_prevu'])),
                _reins[i]['statut'] == 'demandee' ? FkEtiquette.bleu('Demandée') : FkEtiquette.gris('À faire'),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton(onPressed: () => _selectionnerReins(_reins[i]), child: const Text('Choisir')),
                  if (_reins[i]['statut'] == 'demandee')
                    IconButton(tooltip: 'Refuser', onPressed: () => _refuserReins(_reins[i]), icon: const Icon(Icons.close_rounded, color: finRouge, size: 20)),
                ]),
              ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      const FkInfo("L'étudiant fait sa demande dans l'application, puis paie ici. À la validation, son niveau change et le paiement est enregistré dans la caisse."),
    ]);
  }

  // ── Onglet 3 : Liste ────────────────────────────────────────
  List<Map<String, dynamic>> get _listeFiltree {
    final l = _liste.where((e) {
      if (_filtreFiliere.isNotEmpty && '${e['filiere_nom'] ?? ''}' != _filtreFiliere) return false;
      if (_filtreNiveau.isNotEmpty && '${e['niveau'] ?? ''}' != _filtreNiveau) return false;
      return true;
    }).toList();
    l.sort((a, b) => _nomComplet(a).toLowerCase().compareTo(_nomComplet(b).toLowerCase()));
    return l;
  }

  List<String> _valeursDistinctes(String cle) {
    final v = <String>{for (final e in _liste) if ('${e[cle] ?? ''}'.isNotEmpty) '${e[cle]}'}.toList()..sort();
    return v;
  }

  String get _titreListe {
    final f = [
      if (_filtreFiliere.isNotEmpty) _filtreFiliere,
      if (_filtreNiveau.isNotEmpty) _filtreNiveau,
    ];
    return f.isEmpty ? 'Tous les étudiants inscrits' : f.join(' - ');
  }

  Future<void> _imprimerListe() async {
    final l = _listeFiltree;
    if (l.isEmpty) {
      finMessage(context, 'Aucun étudiant à imprimer avec ces filtres.', erreur: true);
      return;
    }
    final doc = pw.Document();
    pw.Widget cell(String t, {bool gras = false}) => pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: pw.Text(finL1(t), style: pw.TextStyle(fontSize: 8.5, fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal)),
        );
    final entetes = ['N°', 'Matricule', 'Nom et prenoms', 'Filiere', 'Niveau', 'Type', 'Date', 'Montant verse'];
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (c) => [
        pw.Text('Liste des etudiants inscrits', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.Text(finL1('Annee ${widget.annee ?? ''}  -  $_titreListe  -  ${l.length} etudiant${l.length > 1 ? 's' : ''}'),
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        pw.SizedBox(height: 10),
        pw.Table(
          border: pw.TableBorder.all(width: 0.4, color: PdfColors.grey500),
          columnWidths: const {
            0: pw.FixedColumnWidth(26),
            1: pw.FixedColumnWidth(80),
            2: pw.FlexColumnWidth(4),
            3: pw.FlexColumnWidth(4),
            4: pw.FixedColumnWidth(55),
            5: pw.FixedColumnWidth(65),
            6: pw.FixedColumnWidth(55),
            7: pw.FixedColumnWidth(70),
          },
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey300), children: [for (final t in entetes) cell(t, gras: true)]),
            for (var i = 0; i < l.length; i++)
              pw.TableRow(children: [
                cell('${i + 1}'),
                cell('${l[i]['matricule'] ?? ''}'),
                cell(_nomComplet(l[i]).toUpperCase(), gras: true),
                cell('${l[i]['filiere_nom'] ?? ''}'),
                cell('${l[i]['niveau'] ?? ''}'),
                cell(l[i]['type'] == 'reinscription' ? 'Reinscription' : 'Nouvelle'),
                cell(dateFr(l[i]['created_at'])),
                cell(fcfa(l[i]['montant_verse'], unite: false)),
              ]),
          ],
        ),
      ],
    ));
    final d = DateTime.now();
    String d2(int n) => n.toString().padLeft(2, '0');
    final suffixe = _titreListe.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final fichier = 'etudiants_inscrits_${finL1(suffixe)}_${d.year}-${d2(d.month)}-${d2(d.day)}.pdf';
    final octets = await doc.save();
    if (!mounted) return;
    final choix = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Liste des étudiants inscrits'),
        content: Text('$_titreListe — ${l.length} étudiant${l.length > 1 ? 's' : ''}.\nQue voulez-vous faire avec ce document ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          OutlinedButton.icon(onPressed: () => Navigator.pop(ctx, 'pdf'), icon: const Icon(Icons.download_rounded, size: 18), label: const Text('Télécharger PDF')),
          FilledButton.icon(onPressed: () => Navigator.pop(ctx, 'imprimer'), icon: const Icon(Icons.print_rounded, size: 18), label: const Text('Imprimer')),
        ],
      ),
    );
    if (choix == 'pdf') {
      await Printing.sharePdf(bytes: octets, filename: fichier);
    } else if (choix == 'imprimer') {
      await Printing.layoutPdf(onLayout: (_) async => octets, name: fichier);
    }
  }

  // Liste « officielle » à remettre aux professeurs ou aux étudiants : ni matricule, ni montant.
  Future<void> _imprimerListeOfficielle() async {
    final l = _listeFiltree;
    if (l.isEmpty) {
      finMessage(context, 'Aucun étudiant à imprimer avec ces filtres.', erreur: true);
      return;
    }
    const bleu = PdfColor.fromInt(0xFF1E3A9E);
    const bleuClair = PdfColor.fromInt(0xFFE6F0FB);
    final cfg = EtablissementConfig.instance;
    final nomEtab = cfg.nom.isEmpty ? 'ETABLISSEMENT' : cfg.nom.toUpperCase();
    pw.ImageProvider? logo;
    try {
      if (cfg.logoUrl.isNotEmpty) logo = await networkImage(cfg.logoUrl);
    } catch (_) {
      logo = null;
    }

    // Regroupement par filière et niveau
    final groupes = <String, List<Map<String, dynamic>>>{};
    for (final e in l) {
      final f = '${e['filiere_nom'] ?? ''}'.trim();
      final n = '${e['niveau'] ?? ''}'.trim();
      final cle = [if (f.isNotEmpty) f, if (n.isNotEmpty) n].join(' - ');
      groupes.putIfAbsent(cle.isEmpty ? 'Etudiants' : cle, () => []).add(e);
    }
    final cles = groupes.keys.toList()..sort();
    final niveaux = <String>{for (final e in l) if ('${e['niveau'] ?? ''}'.isNotEmpty) '${e['niveau']}'}.toList()..sort();
    final filieres = <String>{for (final e in l) if ('${e['filiere_nom'] ?? ''}'.isNotEmpty) '${e['filiere_nom']}'};
    final d = DateTime.now();
    String d2(int n) => n.toString().padLeft(2, '0');
    final date = '${d2(d.day)}/${d2(d.month)}/${d.year}';
    final portee = _filtreFiliere.isNotEmpty || _filtreNiveau.isNotEmpty ? _titreListe : "Ensemble de l'etablissement";

    pw.Widget info(String k, String v) => pw.RichText(
          text: pw.TextSpan(children: [
            pw.TextSpan(text: '$k : ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5)),
            pw.TextSpan(text: finL1(v), style: const pw.TextStyle(fontSize: 9.5)),
          ]),
        );

    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 28),
      footer: (c) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('ScolarHub - liste des etudiants editee le $date', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
        pw.Text('Page ${c.pageNumber} / ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
      ]),
      build: (c) => [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: bleu, width: 1), borderRadius: pw.BorderRadius.circular(10)),
          child: pw.Column(children: [
            if (logo != null) pw.SizedBox(height: 52, child: pw.Image(logo)),
            pw.SizedBox(height: 8),
            pw.Text(finL1(nomEtab), style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: bleu)),
            pw.SizedBox(height: 10),
            pw.Text('LISTE DES ETUDIANTS', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            pw.Text(finL1('$portee'), style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey700)),
          ]),
        ),
        pw.SizedBox(height: 12),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(color: PdfColors.grey100, border: pw.Border.all(color: PdfColors.grey400, width: 0.5), borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              info('Niveaux', niveaux.join(', ')),
              pw.SizedBox(height: 4),
              info('Effectif', '${l.length} etudiant(s)'),
            ])),
            pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              if (filieres.length == 1) info('Filiere', filieres.first) else info('Filieres', '${filieres.length}'),
              pw.SizedBox(height: 4),
              info('Annee academique', '${widget.annee ?? ''}'.replaceAll('-', ' - ')),
              pw.SizedBox(height: 4),
              info('Edite le', date),
            ])),
          ]),
        ),
        for (final cle in cles) ...[
          pw.SizedBox(height: 14),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: pw.BoxDecoration(color: bleuClair, borderRadius: pw.BorderRadius.circular(4)),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text(finL1(cle), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: bleu)),
              pw.Text('${groupes[cle]!.length} etudiant(s)', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
            ]),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: const ['N°', 'Nom', 'Prenom(s)', 'Signature'],
            data: [
              for (var i = 0; i < groupes[cle]!.length; i++)
                ['${i + 1}', finL1('${groupes[cle]![i]['nom'] ?? ''}'.toUpperCase()), finL1('${groupes[cle]![i]['prenoms'] ?? ''}'), ''],
            ],
            columnWidths: const {0: pw.FixedColumnWidth(26), 1: pw.FlexColumnWidth(3), 2: pw.FlexColumnWidth(3.4), 3: pw.FlexColumnWidth(3)},
            cellHeight: 28,
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: bleu),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignment: pw.Alignment.centerLeft,
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4.5),
          ),
        ],
      ],
    ));

    final suffixe = _titreListe.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final fichier = 'Liste_Etudiants_${finL1(suffixe)}_${d.year}-${d2(d.month)}-${d2(d.day)}.pdf';
    final octets = await doc.save();
    if (!mounted) return;
    final choix = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Liste des étudiants'),
        content: Text('$_titreListe — ${l.length} étudiant${l.length > 1 ? 's' : ''}.\nCe document ne montre ni matricule ni montant : il peut être remis aux professeurs ou aux étudiants.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          OutlinedButton.icon(onPressed: () => Navigator.pop(ctx, 'pdf'), icon: const Icon(Icons.download_rounded, size: 18), label: const Text('Télécharger PDF')),
          FilledButton.icon(onPressed: () => Navigator.pop(ctx, 'imprimer'), icon: const Icon(Icons.print_rounded, size: 18), label: const Text('Imprimer')),
        ],
      ),
    );
    if (choix == 'pdf') {
      await Printing.sharePdf(bytes: octets, filename: fichier);
    } else if (choix == 'imprimer') {
      await Printing.layoutPdf(onLayout: (_) async => octets, name: fichier);
    }
  }

  Future<void> _copierListe() async {
    final l = _listeFiltree;
    if (l.isEmpty) {
      finMessage(context, 'Aucun étudiant à copier avec ces filtres.', erreur: true);
      return;
    }
    String c(dynamic v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
    final b = StringBuffer('N;Matricule;Nom;Prenoms;Filiere;Niveau;Type;Date;Montant verse;Statut\n');
    for (var i = 0; i < l.length; i++) {
      b.writeln([
        i + 1,
        c(l[i]['matricule']),
        c(l[i]['nom']),
        c(l[i]['prenoms']),
        c(l[i]['filiere_nom']),
        c(l[i]['niveau']),
        l[i]['type'] == 'reinscription' ? 'Reinscription' : 'Nouvelle',
        dateFr(l[i]['created_at']),
        finNum(l[i]['montant_verse']).round(),
        l[i]['statut'] == 'payee' ? 'Payee' : 'En attente',
      ].join(';'));
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    if (mounted) finMessage(context, 'Liste copiée (${l.length} étudiants) : colle-la dans Excel (Ctrl+V).');
  }

  List<Widget> _vueListe() {
    Widget filtre(String valeur, String t) => ChoiceChip(
          label: Text(t),
          selected: _filtreType == valeur,
          onSelected: (_) {
            setState(() => _filtreType = valeur);
            _chargerListe();
          },
        );
    final filieres = ['', ..._valeursDistinctes('filiere_nom')];
    final niveaux = ['', ..._valeursDistinctes('niveau')];
    final vue = _listeFiltree;
    return [
      FkPanneau(
        titre: 'Liste des inscriptions',
        icone: Icons.view_list_rounded,
        padding: EdgeInsets.zero,
        action: Text('${vue.length} étudiant${vue.length > 1 ? 's' : ''}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              filtre('', 'Toutes'),
              filtre('nouvelle', 'Nouvelles'),
              filtre('reinscription', 'Réinscriptions'),
              SizedBox(
                width: 280,
                child: TextField(
                  controller: _recherche,
                  onSubmitted: (_) => _chargerListe(),
                  decoration: fkDeco(indice: 'Nom ou matricule…', icone: Icons.search_rounded),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(
                width: 320,
                child: FkSelect<String>(
                  libelle: '',
                  valeur: filieres.contains(_filtreFiliere) ? _filtreFiliere : '',
                  options: filieres,
                  texte: (v) => v.isEmpty ? 'Toutes les filières' : v,
                  icone: Icons.school_rounded,
                  onChange: (v) => setState(() => _filtreFiliere = v),
                ),
              ),
              SizedBox(
                width: 200,
                child: FkSelect<String>(
                  libelle: '',
                  valeur: niveaux.contains(_filtreNiveau) ? _filtreNiveau : '',
                  options: niveaux,
                  texte: (v) => v.isEmpty ? 'Tous les niveaux' : v,
                  icone: Icons.stairs_rounded,
                  onChange: (v) => setState(() => _filtreNiveau = v),
                ),
              ),
              FilledButton.icon(
                onPressed: _imprimerListeOfficielle,
                icon: const Icon(Icons.groups_rounded, size: 19),
                label: const Text('Liste des étudiants (PDF)', style: TextStyle(fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15)),
              ),
              OutlinedButton.icon(
                onPressed: _imprimerListe,
                icon: const Icon(Icons.print_rounded, size: 19),
                label: const Text('Détail avec montants', style: TextStyle(fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15)),
              ),
              OutlinedButton.icon(
                onPressed: _copierListe,
                icon: const Icon(Icons.table_chart_rounded, size: 19),
                label: const Text('Copier pour Excel', style: TextStyle(fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15)),
              ),
            ]),
          ),
          _tableInscriptions(vue, vide: 'Aucune inscription pour ces filtres.'),
        ]),
      ),
    ];
  }
}

// ═════════════════════════════════════════════════════════════
// Fiche d'identité du nouvel étudiant (fenêtre)
// ═════════════════════════════════════════════════════════════
class _FicheEtudiant extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const _FicheEtudiant({this.initial});
  @override
  State<_FicheEtudiant> createState() => _FicheEtudiantState();
}

class _FicheEtudiantState extends State<_FicheEtudiant> {
  late final Map<String, TextEditingController> _c;
  String? _sexe;
  String _regime = 'jour';
  String _dateNaissance = '';
  String? _erreur;

  static const _champs = [
    'nom', 'prenoms', 'lieuNaissance', 'nationalite', 'telephone', 'email', 'adresse', 'matricule',
    'urgenceNom', 'urgenceTel', 'urgenceLien', 'nomParent', 'prenomParent', 'telParent', 'emailParent',
  ];

  @override
  void initState() {
    super.initState();
    final i = widget.initial ?? {};
    _c = {for (final k in _champs) k: TextEditingController(text: '${i[k] ?? (k == 'nationalite' ? 'Burkinabè' : '')}')};
    _sexe = (i['sexe'] ?? '') == '' ? null : '${i['sexe']}';
    _regime = '${i['regime'] ?? 'jour'}';
    _dateNaissance = '${i['dateNaissance'] ?? ''}';
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  int _chiffres(String v) => v.replaceAll(RegExp(r'\D'), '').length;
  String _t(String k) => _c[k]!.text.trim();

  Future<void> _date() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_dateNaissance) ?? DateTime(2003, 1, 1),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _dateNaissance = dateIso(d));
  }

  void _valider() {
    if (_t('nom').isEmpty || _t('prenoms').isEmpty) return setState(() => _erreur = 'Nom et prénoms requis.');
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_t('email'))) return setState(() => _erreur = 'Une adresse e-mail valide est requise.');
    if (_chiffres(_t('telephone')) < 8) return setState(() => _erreur = "Téléphone de l'étudiant requis (8 chiffres minimum).");
    if (_t('adresse').isEmpty) return setState(() => _erreur = 'Adresse requise.');
    if (_t('urgenceNom').isEmpty || _t('urgenceLien').isEmpty || _chiffres(_t('urgenceTel')) < 8) {
      return setState(() => _erreur = 'Personne à prévenir requise (nom, lien et téléphone de 8 chiffres).');
    }
    Navigator.pop<Map<String, dynamic>>(context, {
      for (final k in _champs)
        if (_t(k).isNotEmpty) k: _t(k),
      'sexe': _sexe ?? '',
      'regime': _regime,
      'dateNaissance': _dateNaissance,
    });
  }

  Widget _duo(Widget a, Widget b) => LayoutBuilder(builder: (_, w) {
        if (w.maxWidth < 440) return Column(children: [a, const SizedBox(height: 10), b]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]);
      });

  Widget _ch(String cle, String lib, {bool requis = false, TextInputType? type}) =>
      FkChamp(libelle: lib, requis: requis, controller: _c[cle], type: type);

  Widget _titre(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: fkMarine)),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Fiche du nouvel étudiant"),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _duo(_ch('nom', 'Nom', requis: true), _ch('prenoms', 'Prénoms', requis: true)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('Masculin'), selected: _sexe == 'M', onSelected: (_) => setState(() => _sexe = 'M')),
              ChoiceChip(label: const Text('Féminin'), selected: _sexe == 'F', onSelected: (_) => setState(() => _sexe = 'F')),
              ChoiceChip(label: const Text('Cours du jour'), selected: _regime == 'jour', onSelected: (_) => setState(() => _regime = 'jour')),
              ChoiceChip(label: const Text('Cours du soir'), selected: _regime == 'soir', onSelected: (_) => setState(() => _regime = 'soir')),
            ]),
            const SizedBox(height: 10),
            _duo(
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const FkLibelle('Date de naissance'),
                InkWell(
                  onTap: _date,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
                    child: Text(_dateNaissance.isEmpty ? 'Choisir…' : dateFr(_dateNaissance)),
                  ),
                ),
              ]),
              _ch('lieuNaissance', 'Lieu de naissance'),
            ),
            const SizedBox(height: 10),
            _duo(_ch('nationalite', 'Nationalité'), _ch('matricule', 'Matricule (anciens étudiants)')),
            _titre('Contact'),
            _duo(_ch('telephone', 'Téléphone', requis: true, type: TextInputType.phone), _ch('email', 'E-mail', requis: true, type: TextInputType.emailAddress)),
            const SizedBox(height: 10),
            _ch('adresse', 'Adresse', requis: true),
            _titre('Personne à prévenir'),
            _duo(_ch('urgenceNom', 'Nom', requis: true), _ch('urgenceTel', 'Téléphone', requis: true, type: TextInputType.phone)),
            const SizedBox(height: 10),
            _ch('urgenceLien', 'Lien (père, mère, tuteur…)', requis: true),
            _titre('Tuteur / parent (facultatif : crée son compte parent)'),
            _duo(_ch('nomParent', 'Nom'), _ch('prenomParent', 'Prénoms')),
            const SizedBox(height: 10),
            _duo(_ch('telParent', 'Téléphone', type: TextInputType.phone), _ch('emailParent', 'E-mail', type: TextInputType.emailAddress)),
            if (_erreur != null) ...[
              const SizedBox(height: 12),
              Text(_erreur!, style: const TextStyle(color: finRouge, fontWeight: FontWeight.w700)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(onPressed: _valider, child: const Text('Valider la fiche')),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════
// Choix d'un étudiant à réinscrire (recherche dans la liste)
// ═════════════════════════════════════════════════════════════
class _ChoixReinscription extends StatefulWidget {
  final List<Map<String, dynamic>> liste;
  const _ChoixReinscription({required this.liste});
  @override
  State<_ChoixReinscription> createState() => _ChoixReinscriptionState();
}

class _ChoixReinscriptionState extends State<_ChoixReinscription> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final vus = widget.liste.where((r) => '${r['nom']} ${r['prenoms']} ${r['matricule']}'.toLowerCase().contains(q)).toList();
    return AlertDialog(
      title: const Text('Étudiant à réinscrire'),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(children: [
          TextField(autofocus: true, onChanged: (v) => setState(() => _q = v), decoration: fkDeco(indice: 'Nom ou matricule…', icone: Icons.search_rounded)),
          const SizedBox(height: 10),
          Expanded(
            child: vus.isEmpty
                ? const Center(child: Text('Aucune réinscription en attente.', style: TextStyle(color: finGris)))
                : ListView.builder(
                    itemCount: vus.length,
                    itemBuilder: (_, i) {
                      final r = vus[i];
                      return ListTile(
                        dense: true,
                        title: Text('${r['nom']} ${r['prenoms'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('${r['matricule']} · ${r['niveau_precedent'] ?? '?'} → ${r['niveau_cible']}'),
                        trailing: r['statut'] == 'demandee' ? FkEtiquette.bleu('Demandée') : FkEtiquette.gris('À faire'),
                        onTap: () => Navigator.pop(context, r),
                      );
                    },
                  ),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
    );
  }
}


// ═════════════════════════════════════════════════════════════
// Étudiant hors liste : recherche, choix du niveau, création de la réinscription
// ═════════════════════════════════════════════════════════════
class _DialogHorsListe extends StatefulWidget {
  const _DialogHorsListe();
  @override
  State<_DialogHorsListe> createState() => _DialogHorsListeState();
}

class _DialogHorsListeState extends State<_DialogHorsListe> {
  final _q = TextEditingController();
  Timer? _delai;
  List<Map<String, dynamic>> _res = [];
  List<String> _niveaux = ['Licence 1', 'Licence 2', 'Licence 3', 'Master 1', 'Master 2'];
  bool _cherche = false;
  bool _envoi = false;
  Map<String, dynamic>? _choisi;
  String? _niveau;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _chercher();
  }

  @override
  void dispose() {
    _delai?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _surSaisie(String _) {
    _delai?.cancel();
    _delai = Timer(const Duration(milliseconds: 450), _chercher);
  }

  Future<void> _chercher() async {
    setState(() => _cherche = true);
    final r = await FinanceService.reinscriptionsHorsListe(_q.text.trim());
    if (!mounted) return;
    setState(() {
      _cherche = false;
      if (r['success'] == true) {
        _res = ((r['liste'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final n = ((r['niveaux'] as List?) ?? const []).map((e) => '$e').toList();
        if (n.isNotEmpty) _niveaux = n;
        _erreur = null;
      } else {
        _erreur = '${r['message'] ?? 'Recherche impossible.'}';
      }
    });
  }

  Future<void> _creer() async {
    if (_choisi == null || _niveau == null) return;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    final r = await FinanceService.creerReinscriptionHorsListe({'etudiant_id': _choisi!['id'], 'niveau_cible': _niveau});
    if (!mounted) return;
    if (r['success'] == true) {
      Navigator.pop(context, Map<String, dynamic>.from(r['reinscription'] as Map));
    } else {
      setState(() {
        _envoi = false;
        _erreur = '${r['message'] ?? 'Création impossible.'}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _choisi;
    return AlertDialog(
      title: Text(c == null ? 'Étudiant hors liste' : 'Niveau de destination'),
      content: SizedBox(
        width: 480,
        height: 430,
        child: c == null
            ? Column(children: [
                const Text("Étudiants sans réinscription préparée cette année. Cherche par nom ou matricule.", style: TextStyle(fontSize: 12.5, color: finGris)),
                const SizedBox(height: 8),
                TextField(controller: _q, autofocus: true, onChanged: _surSaisie, decoration: fkDeco(indice: 'Nom ou matricule (2 lettres minimum)…', icone: Icons.search_rounded)),
                const SizedBox(height: 10),
                Expanded(
                  child: _cherche
                      ? const Center(child: CircularProgressIndicator())
                      : _res.isEmpty
                          ? Center(child: Text(_q.text.trim().length < 2 ? 'Tape au moins 2 lettres.' : 'Aucun étudiant trouvé.', style: const TextStyle(color: finGris)))
                          : ListView.builder(
                              itemCount: _res.length,
                              itemBuilder: (_, i) {
                                final e = _res[i];
                                return ListTile(
                                  dense: true,
                                  title: Text('${e['nom'] ?? ''} ${e['prenoms'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text('${e['matricule']} · ${e['filiere_nom'] ?? '—'} · ${e['niveau'] ?? '?'}'),
                                  trailing: e['affecte'] == true ? FkEtiquette.bleu("Affecté") : null,
                                  onTap: () => setState(() {
                                    _choisi = e;
                                    _niveau = null;
                                    _erreur = null;
                                  }),
                                );
                              },
                            ),
                ),
                if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_erreur!, style: const TextStyle(color: finRouge, fontWeight: FontWeight.w700))),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${c['nom'] ?? ''} ${c['prenoms'] ?? ''}'.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text('${c['matricule']} · ${c['filiere_nom'] ?? '—'} · niveau actuel : ${c['niveau'] ?? '?'}', style: const TextStyle(color: finGris, fontSize: 12.5)),
                const SizedBox(height: 16),
                FkSelect<String>(
                  libelle: "Réinscrire en",
                  requis: true,
                  valeur: _niveau,
                  options: _niveaux,
                  texte: (v) => v,
                  onChange: (v) => setState(() => _niveau = v),
                ),
                const SizedBox(height: 8),
                const Text("Même niveau que l'actuel : redoublement. Niveau supérieur : passage.", style: TextStyle(fontSize: 12, color: finGris)),
                if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_erreur!, style: const TextStyle(color: finRouge, fontWeight: FontWeight.w700))),
              ]),
      ),
      actions: [
        if (c != null) TextButton(onPressed: _envoi ? null : () => setState(() => _choisi = null), child: const Text('Retour')),
        TextButton(onPressed: _envoi ? null : () => Navigator.pop(context), child: const Text('Fermer')),
        if (c != null)
          FilledButton(
            onPressed: (_niveau == null || _envoi) ? null : _creer,
            child: Text(_envoi ? 'Création…' : 'Continuer'),
          ),
      ],
    );
  }
}
