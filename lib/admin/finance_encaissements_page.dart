// lib/admin/finance_encaissements_page.dart
// Encaissements (d'après la maquette) : résumé du jour, nouvel encaissement, paiements Mobile Money
// à vérifier, historique des encaissements.
import 'package:flutter/material.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';
import 'admin_finances_caisse.dart';

const _mobiles = ['orange_money', 'moov_money', 'wave', 'mtn_momo'];

class FinanceEncaissementsPage extends StatefulWidget {
  final String? annee;
  final void Function(String cle)? onAller;
  const FinanceEncaissementsPage({super.key, required this.annee, this.onAller});
  @override
  State<FinanceEncaissementsPage> createState() => _FinanceEncaissementsPageState();
}

class _FinanceEncaissementsPageState extends State<FinanceEncaissementsPage> {
  Map<String, dynamic>? _d;
  List<Map<String, dynamic>> _etudiants = [];
  bool _charge = true;
  String? _erreur;

  // Formulaire
  final _recherche = TextEditingController();
  final _montant = TextEditingController();
  final _reference = TextEditingController();
  final _observation = TextEditingController();
  Map<String, dynamic>? _etu;
  Map<String, dynamic>? _sit;
  List<Map<String, dynamic>> _tranches = [];
  int? _tranche;
  String _mode = 'especes';
  bool _aVerifier = true;
  bool _envoi = false;
  bool _chargeEtu = false;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  @override
  void dispose() {
    _recherche.dispose();
    _montant.dispose();
    _reference.dispose();
    _observation.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _liste(dynamic v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _recharger() async {
    final res = await Future.wait([FinanceService.encaissements(widget.annee), FinanceService.etudiants(annee: widget.annee)]);
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (res[0]['success'] == true) {
        _d = res[0];
        _erreur = null;
      } else {
        _erreur = '${res[0]['message']}';
      }
      if (res[1]['success'] == true) _etudiants = _liste(res[1]['data']);
    });
  }

  String _jour(dynamic iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    String d2(int n) => n.toString().padLeft(2, '0');
    return '${d2(d.day)}/${d2(d.month)}/${d.year}';
  }

  // ── Choix de l'étudiant ─────────────────────────────────────
  List<Map<String, dynamic>> get _suggestions {
    final q = _recherche.text.trim().toLowerCase();
    if (q.length < 2 || _etu != null) return const [];
    return _etudiants.where((e) => '${e['nom']} ${e['prenoms']} ${e['matricule']}'.toLowerCase().contains(q)).take(6).toList();
  }

  Future<void> _choisir(Map<String, dynamic> e) async {
    setState(() {
      _etu = e;
      _recherche.text = '${'${e['nom'] ?? ''}'.toUpperCase()} ${e['prenoms'] ?? ''} · ${e['matricule'] ?? ''}';
      _chargeEtu = true;
      _sit = null;
      _tranches = [];
      _tranche = null;
    });
    final r = await FinanceService.detailEtudiant(e['id'], widget.annee);
    if (!mounted) return;
    setState(() {
      _chargeEtu = false;
      if (r['success'] == true) {
        _sit = Map<String, dynamic>.from(r['situation'] as Map);
        final l = <Map<String, dynamic>>[];
        for (final ligne in ((_sit!['lignes'] as List?) ?? const [])) {
          for (final t in (((ligne as Map)['tranches'] as List?) ?? const [])) {
            final m = Map<String, dynamic>.from(t as Map);
            if (m['statut'] != 'payee') l.add(m);
          }
        }
        _tranches = l;
        _tranche = l.isEmpty ? null : (l.first['numero'] as num?)?.toInt();
        _preremplir();
      } else {
        finMessage(context, '${r['message']}', erreur: true);
      }
    });
  }

  void _preremplir() {
    final reste = finNum(_sit?['reste']);
    final t = _tranches.where((x) => (x['numero'] as num?)?.toInt() == _tranche).toList();
    final du = t.isEmpty ? reste : finNum(t.first['montant']);
    final propose = du > reste ? reste : du;
    _montant.text = propose > 0 ? '${propose.round()}' : '';
  }

  void _effacerEtudiant() {
    setState(() {
      _etu = null;
      _sit = null;
      _tranches = [];
      _tranche = null;
      _recherche.clear();
      _montant.clear();
    });
  }

  num get _montantAPayer {
    final t = _tranches.where((x) => (x['numero'] as num?)?.toInt() == _tranche).toList();
    return t.isEmpty ? finNum(_sit?['reste']) : finNum(t.first['montant']);
  }

  bool get _mobile => _mobiles.contains(_mode);
  bool get _verifForcee => _mobile && !FinDroits.peut('clotures');
  bool get _verifActive => _mobile && (_verifForcee || _aVerifier);

  Future<void> _valider() async {
    if (_etu == null) {
      finMessage(context, "Choisis d'abord l'étudiant.", erreur: true);
      return;
    }
    final m = int.tryParse(_montant.text.replaceAll(' ', '')) ?? 0;
    if (m <= 0) {
      finMessage(context, 'Saisis le montant versé.', erreur: true);
      return;
    }
    final ref = _reference.text.trim();
    if ((_mode == 'virement' || _mode == 'cheque' || _verifActive) && ref.isEmpty) {
      finMessage(context, _mode == 'cheque' ? 'Saisis le numéro du chèque.' : 'Saisis la référence de la transaction.', erreur: true);
      return;
    }
    setState(() => _envoi = true);
    Map<String, dynamic> corps({bool exces = false}) => {
          'etudiant_id': _etu!['id'],
          'montant': m,
          'mode': _mode,
          'reference': ref,
          'note': _observation.text.trim(),
          if (_verifActive) 'a_verifier': true,
          if (exces) 'autoriser_excedent': true,
        };
    var r = await FinanceService.encaisser(corps(), annee: widget.annee);
    if (!mounted) return;
    if (r['status'] == 409 && r['code'] == 'EXCEDENT') {
      final oui = await finConfirmer(context, 'Trop-perçu', '${r['message']}', oui: 'Enregistrer quand même');
      if (!oui || !mounted) {
        setState(() => _envoi = false);
        return;
      }
      r = await FinanceService.encaisser(corps(exces: true), annee: widget.annee);
      if (!mounted) return;
    }
    setState(() => _envoi = false);
    if (r['success'] != true) {
      finMessage(context, '${r['message']}', erreur: true);
      return;
    }
    _effacerEtudiant();
    _reference.clear();
    _observation.clear();
    await _recharger();
    if (!mounted) return;
    if (r['en_attente'] == true) {
      finMessage(context, 'Paiement enregistré : en attente de vérification.');
    } else {
      final voir = await finConfirmer(context, 'Paiement enregistré', "Ouvrir le reçu pour l'imprimer et le remettre à l'étudiant ?", oui: 'Ouvrir le reçu');
      if (voir && mounted) await ouvrirRecu(context, r['versement_id']);
    }
  }

  // ── Vérification d'un paiement Mobile Money ─────────────────
  Future<void> _verifier(Map<String, dynamic> p) async {
    final motif = TextEditingController();
    final choix = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Vérifier le paiement'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${'${p['nom'] ?? ''}'.toUpperCase()} ${p['prenoms'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('${fcfa(p['montant'])} · ${p['mode_label']}'),
          Text('Référence : ${p['reference']}'),
          const SizedBox(height: 10),
          const Text("Vérifie que la transaction figure bien dans le message de l'opérateur avant de valider.", style: TextStyle(fontSize: 12.5, color: finGris)),
          const SizedBox(height: 10),
          TextField(controller: motif, decoration: const InputDecoration(labelText: 'Motif (si rejet)', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer')),
          TextButton(onPressed: () => Navigator.pop(c, 'rejeter'), child: const Text('Rejeter', style: TextStyle(color: finRouge))),
          FilledButton(onPressed: () => Navigator.pop(c, 'valider'), style: FilledButton.styleFrom(backgroundColor: finVert), child: const Text('Valider le paiement')),
        ],
      ),
    );
    if (choix == null || !mounted) return;
    final r = await FinanceService.verifierVersement(p['id'], choix, motif: motif.text.trim());
    if (!mounted) return;
    finMessage(context, r['success'] == true ? '${r['message']}' : '${r['message']}', erreur: r['success'] != true);
    await _recharger();
    if (r['success'] == true && choix == 'valider' && mounted) {
      final voir = await finConfirmer(context, 'Paiement validé', 'Ouvrir le reçu ?', oui: 'Ouvrir le reçu');
      if (voir && mounted) await ouvrirRecu(context, p['id']);
    }
  }

  Future<void> _ouvrirCaisseDuJour() async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: const Text('Caisse du jour et clôture')), body: const AdminFinancesCaisse())));
    if (mounted) _recharger();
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
    return Container(
      color: fkFond,
      child: LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 1000;
        final verif = _panneauVerifier();
        final histo = _panneauHistorique();
        return RefreshIndicator(
          onRefresh: _recharger,
          child: ListView(padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
            FkEntete(
              icone: Icons.credit_card_rounded,
              titre: 'Encaissements',
              sousTitre: 'Enregistrer, vérifier et suivre les paiements de scolarité. Année ${widget.annee ?? ''}.',
              libelleBouton: FinDroits.peut('journal') ? 'Voir le journal complet' : null,
              iconeBouton: Icons.list_alt_rounded,
              onBouton: () => widget.onAller?.call('journal'),
            ),
            if (FinDroits.peut('caisse'))
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    onPressed: _ouvrirCaisseDuJour,
                    icon: const Icon(Icons.lock_clock_rounded, size: 18),
                    label: const Text('Caisse du jour & clôture'),
                    style: OutlinedButton.styleFrom(foregroundColor: fkBleuVif, side: const BorderSide(color: fkBleuVif), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            _kpis(),
            const SizedBox(height: 16),
            if (FinDroits.peut('encaisser')) ...[_panneauFormulaire(), const SizedBox(height: 16)],
            if (large)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 5, child: verif), const SizedBox(width: 16), Expanded(flex: 6, child: histo)])
            else ...[verif, const SizedBox(height: 14), histo],
            const SizedBox(height: 16),
            _bonASavoir(),
          ]),
        );
      }),
    );
  }

  Widget _kpis() {
    final k = Map<String, dynamic>.from(_d!['kpis'] as Map);
    return FkRangeeKpi(cartes: [
      FkKpi(icone: Icons.savings_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: "Total encaissé aujourd'hui", valeur: fcfa(k['total_jour']), note: 'Paiements validés'),
      FkKpi(icone: Icons.check_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Paiements enregistrés', valeur: '${k['nb_jour']}', note: "Aujourd'hui"),
      FkKpi(icone: Icons.schedule_rounded, couleur: finOrange, fond: const Color(0xFFFFEBC9), titre: 'En attente de vérification', valeur: '${k['nb_attente']}', note: 'Mobile Money'),
      FkKpi(icone: Icons.receipt_long_rounded, couleur: const Color(0xFF6D4AFF), fond: const Color(0xFFEDE6FF), titre: 'Reçus générés', valeur: '${k['nb_recus_jour']}', note: "Aujourd'hui"),
    ]);
  }

  // ── Nouvel encaissement ─────────────────────────────────────
  Widget _panneauFormulaire() {
    final sug = _suggestions;
    final typeFrais = _sit == null ? '' : (finNum(_sit!['paye']) <= 0 ? 'Inscription' : 'Scolarité');
    return FkPanneau(
      titre: 'Nouvel encaissement',
      icone: Icons.add_circle_outline_rounded,
      child: LayoutBuilder(builder: (context, b) {
        final cols = b.maxWidth >= 1000 ? 4 : (b.maxWidth >= 640 ? 2 : 1);
        final w = (b.maxWidth - 16 * (cols - 1)) / cols;
        Widget col(List<Widget> l) => SizedBox(width: w, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final x in l) Padding(padding: const EdgeInsets.only(bottom: 12), child: x)]));
        final etudiant = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const FkLibelle('Étudiant', requis: true),
          TextField(
            controller: _recherche,
            onChanged: (_) => setState(() {
              if (_etu != null) {
                _etu = null;
                _sit = null;
                _tranches = [];
                _tranche = null;
              }
            }),
            decoration: fkDeco(indice: 'Rechercher un étudiant (nom ou matricule)…', icone: _etu == null ? Icons.search_rounded : Icons.check_circle_rounded),
          ),
          if (sug.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure), boxShadow: [BoxShadow(color: fkMarine.withValues(alpha: 0.08), blurRadius: 8)]),
              child: Column(children: [
                for (final e in sug)
                  ListTile(
                    dense: true,
                    title: Text('${'${e['nom'] ?? ''}'.toUpperCase()} ${e['prenoms'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${e['matricule'] ?? ''} · ${e['filiere_nom'] ?? ''} / ${e['niveau'] ?? ''}'),
                    onTap: () => _choisir(e),
                  ),
              ]),
            ),
        ]);
        final tranche = FkSelect<int>(
          libelle: 'Tranche',
          requis: true,
          valeur: _tranche,
          options: [for (final t in _tranches) (t['numero'] as num).toInt()],
          indice: _etu == null ? '— Choisis un étudiant —' : (_tranches.isEmpty ? 'Tout est payé' : 'Choisir…'),
          texte: (v) => 'Tranche $v',
          onChange: (v) => setState(() {
            _tranche = v;
            _preremplir();
          }),
        );
        final moyen = FkSelect<String>(
          libelle: 'Moyen de paiement',
          requis: true,
          valeur: _mode,
          options: FinParams.modes(kModes.keys),
          icone: Icons.phone_android_rounded,
          texte: (v) => kModes[v] ?? v,
          onChange: (v) => setState(() => _mode = v),
        );
        final colonnes = [
          col([
            etudiant,
            FkChamp(libelle: 'Filière / Niveau', valeur: _etu == null ? '— Sélection automatique —' : '${_etu!['filiere_nom'] ?? ''} / ${_etu!['niveau'] ?? ''}'),
            FkChamp(libelle: 'Type de frais', valeur: _etu == null ? '— Automatique —' : typeFrais),
          ]),
          col([
            tranche,
            FkChamp(libelle: 'Montant à payer', valeur: _etu == null ? '—' : fcfa(_montantAPayer)),
            FkChamp(libelle: 'Montant versé', requis: true, controller: _montant, type: TextInputType.number, suffixe: 'FCFA'),
          ]),
          col([
            moyen,
            FkChamp(libelle: _mobile ? 'Référence (Transaction)' : 'Référence', controller: _reference, indice: _mobile ? 'OM20261127084532' : 'N° de chèque ou de virement'),
            FkChamp(libelle: 'Date du paiement', valeur: _jour(DateTime.now().toIso8601String())),
          ]),
          col([
            FkChamp(libelle: 'Observation (optionnel)', controller: _observation, lignes: 3, indice: 'Informations complémentaires…'),
            if (_mobile)
              _verifForcee
                  ? const FkInfo('Ce paiement Mobile Money sera vérifié avant validation.')
                  : SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('À vérifier avant validation', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      value: _aVerifier,
                      onChanged: (v) => setState(() => _aVerifier = v),
                    ),
            FilledButton.icon(
              onPressed: _envoi || _chargeEtu ? null : _valider,
              icon: _envoi ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check_rounded, size: 20),
              label: Text(_verifActive ? 'Enregistrer (à vérifier)' : 'Valider le paiement', style: const TextStyle(fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(vertical: 16)),
            ),
          ]),
        ];
        return Wrap(spacing: 16, runSpacing: 4, children: colonnes);
      }),
    );
  }

  // ── Paiements à vérifier ────────────────────────────────────
  Widget _panneauVerifier() {
    final l = _liste(_d!['attente']);
    final peutVerifier = FinDroits.peut('clotures');
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fkBordure),
        boxShadow: [BoxShadow(color: fkMarine.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: const Color(0xFFFFE9A8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(children: [
              const Icon(Icons.schedule_rounded, color: fkMarine),
              const SizedBox(width: 8),
              const Expanded(child: Text('Paiements à vérifier (Mobile Money)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: fkMarine))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFF5B800), borderRadius: BorderRadius.circular(14)),
                child: Text('${l.length} en attente', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: fkMarine)),
              ),
            ]),
          ),
          FkTableau(
            colonnes: const ['#', 'Étudiant', 'Montant', 'Moyen', 'Référence', 'Date', 'Action'],
            poids: const [1, 4, 3, 3, 4, 3, 3],
            largeurMin: 620,
            vide: 'Aucun paiement à vérifier.',
            lignes: [
              for (var i = 0; i < l.length && i < 6; i++)
                [
                  fkCell('${i + 1}'),
                  fkCell('${'${l[i]['nom'] ?? ''}'.toUpperCase()} ${l[i]['prenoms'] ?? ''}', gras: true),
                  fkCell(fcfa(l[i]['montant'], unite: false)),
                  fkCell('${l[i]['mode_label']}'),
                  fkCell('${l[i]['reference'] ?? ''}'),
                  fkCell(_jour(l[i]['date'])),
                  peutVerifier
                      ? FilledButton.icon(
                          onPressed: () => _verifier(l[i]),
                          icon: const Icon(Icons.visibility_outlined, size: 15),
                          label: const Text('Vérifier', style: TextStyle(fontSize: 12)),
                          style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                        )
                      : FkEtiquette.orange('En attente'),
                ],
            ],
          ),
          if (l.length > 6) Padding(padding: const EdgeInsets.all(10), child: Text('+ ${l.length - 6} autres en attente', style: const TextStyle(color: finGris, fontSize: 12.5))),
        ]),
      ),
    );
  }

  // ── Historique des encaissements ────────────────────────────
  Widget _panneauHistorique() {
    final l = _liste(_d!['recents']).take(6).toList();
    return FkPanneau(
      titre: 'Historique des encaissements',
      icone: Icons.list_alt_rounded,
      padding: EdgeInsets.zero,
      action: TextButton(
        onPressed: FinDroits.peut('journal') ? () => widget.onAller?.call('journal') : null,
        child: const Text('Voir tout →', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      child: FkTableau(
        colonnes: const ['Reçu', 'Étudiant', 'Type', 'Montant', 'Moyen', 'Statut', 'Action'],
        poids: const [3, 4, 3, 3, 3, 3, 2],
        largeurMin: 700,
        vide: 'Aucun encaissement.',
        lignes: [
          for (final p in l)
            [
              Text('${p['numero_recu'] ?? '—'}', style: const TextStyle(fontSize: 12.5, color: fkBleuVif, fontWeight: FontWeight.w700)),
              fkCell('${'${p['nom'] ?? ''}'.toUpperCase()} ${p['prenoms'] ?? ''}', gras: true),
              fkCell('${p['type']}'),
              fkCell(fcfa(p['montant'], unite: false)),
              fkCell('${p['mode_label']}'),
              p['statut'] == 'reussi' ? FkEtiquette.vert('Validé') : FkEtiquette.orange('En attente'),
              p['statut'] == 'reussi'
                  ? IconButton(tooltip: 'Reçu', visualDensity: VisualDensity.compact, icon: const Icon(Icons.download_rounded, color: fkBleuVif), onPressed: () => ouvrirRecu(context, p['id']))
                  : const Icon(Icons.hourglass_top_rounded, color: finGris, size: 20),
            ],
        ],
      ),
    );
  }

  Widget _bonASavoir() {
    Widget ligne(String t) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.check_rounded, size: 16, color: finVert),
            const SizedBox(width: 6),
            Expanded(child: Text(t, style: const TextStyle(fontSize: 12.5, color: finTexte))),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFEAF2FF), Color(0xFFD7E6FB)]),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fkBordure),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.info_rounded, color: fkBleuVif, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Bon à savoir', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: fkBleuVif)),
            ligne('Chaque paiement génère automatiquement un reçu disponible en PDF.'),
            ligne('Les paiements Mobile Money sont vérifiés avant validation.'),
            ligne("En cas de retard, un rappel est envoyé aux parents et l'accès aux notes peut être bloqué."),
          ]),
        ),
        const SizedBox(width: 12),
        const Icon(Icons.verified_rounded, size: 56, color: Color(0xFF7AA6E0)),
      ]),
    );
  }
}
