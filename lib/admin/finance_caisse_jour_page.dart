// lib/admin/finance_caisse_jour_page.dart
// « Caisse du jour et clôture » au nouveau design (même style que les autres pages Finance) :
// en-tête, navigation par date, cartes de chiffres, encaissements du jour, clôture, historique.
import 'package:flutter/material.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';
import 'admin_finances_caisse.dart' show SelecteurEtudiantGuichet;
import 'admin_finances_etudiants.dart';

String _heure(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String _libMode(dynamic m) => kModes['$m'] ?? '$m';

List<Map<String, dynamic>> _liste(dynamic v) =>
    ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

class FinanceCaisseJourPage extends StatefulWidget {
  const FinanceCaisseJourPage({super.key});
  @override
  State<FinanceCaisseJourPage> createState() => _FinanceCaisseJourPageState();
}

class _FinanceCaisseJourPageState extends State<FinanceCaisseJourPage> {
  DateTime _jour = DateTime.now();
  Map<String, dynamic>? _d;
  List<Map<String, dynamic>> _clotures = [];
  num _totalEcarts = 0;
  String? _erreur;
  bool _charge = true;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  bool get _estAujourdhui {
    final n = DateTime.now();
    return _jour.year == n.year && _jour.month == n.month && _jour.day == n.day;
  }

  Future<void> _recharger() async {
    setState(() {
      _charge = true;
      _erreur = null;
    });
    final r = await FinanceService.caisseJour(dateIso(_jour));
    Map<String, dynamic>? cl;
    if (FinDroits.peut('clotures')) cl = await FinanceService.clotures();
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (r['success'] == true) {
        _d = r;
      } else {
        _erreur = '${r['message'] ?? 'Erreur.'}';
      }
      if (cl != null && cl['success'] == true) {
        _clotures = _liste(cl['data']);
        _totalEcarts = finNum(cl['total_ecarts']);
      }
    });
  }

  void _decaler(int n) {
    final j = _jour.add(Duration(days: n));
    if (j.isAfter(DateTime.now())) return;
    setState(() => _jour = j);
    _recharger();
  }

  Future<void> _choisirDate() async {
    final d = await showDatePicker(context: context, initialDate: _jour, firstDate: DateTime(2020), lastDate: DateTime.now());
    if (d == null || !mounted) return;
    setState(() => _jour = d);
    _recharger();
  }

  Future<void> _nouvelEncaissement() async {
    final etu = await finFeuille<Map<String, dynamic>>(context, titre: 'Qui paie ?', contenu: (c) => const SelecteurEtudiantGuichet());
    if (etu == null || !mounted) return;
    final id = await finFeuille<dynamic>(
      context,
      titre: 'Encaisser — ${etu['prenoms'] ?? ''} ${etu['nom'] ?? ''}',
      contenu: (c) => FinFormEncaisser(etudiantId: etu['id'], reste: finNum(etu['reste'])),
    );
    if (id == null || !mounted) return;
    await _recharger();
    if (!mounted) return;
    final voir = await finConfirmer(context, 'Paiement enregistré', "Ouvrir le reçu pour l'imprimer et le remettre à l'étudiant ?", oui: 'Ouvrir le reçu');
    if (voir && mounted) await ouvrirRecu(context, id);
  }

  Future<void> _cloturer() async {
    final acl = Map<String, dynamic>.from((_d?['a_cloturer'] ?? {}) as Map);
    final attendu = finNum(acl['attendu_especes']).round();
    final autres = finNum(acl['autres_modes']);
    final compte = TextEditingController();
    final note = TextEditingController();
    final ok = await finFeuille<bool>(context, titre: 'Clôturer ma caisse du ${dateFr(dateIso(_jour))}', contenu: (c) {
      return StatefulBuilder(builder: (c, setS) {
        final cpt = int.tryParse(compte.text.replaceAll(' ', ''));
        final ecart = cpt == null ? null : cpt - attendu;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FkInfo("Espèces attendues (d'après les reçus) : ${fcfa(attendu)}.\n"
              'Autres modes (virement, chèque, mobile money) : ${fcfa(autres)} — à ne pas compter dans le tiroir-caisse.'),
          const SizedBox(height: 14),
          FkChamp(
            libelle: 'Espèces comptées dans la caisse',
            requis: true,
            controller: compte,
            suffixe: 'FCFA',
            indice: 'Compte les billets et pièces, puis saisis le total',
            type: TextInputType.number,
            onChanged: (_) => setS(() {}),
          ),
          if (ecart != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ecart == 0
                  ? FkEtiquette.vert('Caisse juste')
                  : FkEtiquette.rouge('Écart : ${ecart > 0 ? '+' : ''}${fcfa(ecart)} (${ecart > 0 ? 'excédent' : 'manquant'})'),
            ),
          const SizedBox(height: 12),
          FkChamp(
            libelle: ecart != null && ecart != 0 ? "Explication de l'écart" : 'Note (facultatif)',
            requis: ecart != null && ecart != 0,
            controller: note,
            lignes: 2,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: fkBleuVif,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.lock_rounded, size: 19),
              label: const Text('Clôturer la journée', style: TextStyle(fontWeight: FontWeight.w800)),
              onPressed: () async {
                final v = int.tryParse(compte.text.replaceAll(' ', ''));
                if (v == null || v < 0) {
                  finMessage(c, 'Saisis le montant compté en caisse.', erreur: true);
                  return;
                }
                if (v != attendu && note.text.trim().isEmpty) {
                  finMessage(c, "Explique l'écart dans la note.", erreur: true);
                  return;
                }
                final oui = await finConfirmer(c, 'Clôturer la caisse ?',
                    'Ces encaissements seront verrouillés dans ta caisse. Cette action ne peut pas être annulée par toi.',
                    oui: 'Clôturer');
                if (!oui || !c.mounted) return;
                final r = await FinanceService.cloturerCaisse(dateIso(_jour), v, note.text.trim());
                if (!c.mounted) return;
                if (r['success'] == true) {
                  Navigator.pop(c, true);
                } else {
                  finMessage(c, '${r['message']}', erreur: true);
                }
              },
            ),
          ),
        ]);
      });
    });
    if (ok == true) {
      if (mounted) finMessage(context, 'Caisse clôturée.');
      _recharger();
    }
  }

  // ── Interface ───────────────────────────────────────────────
  Widget _barreDate() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fkBordure),
      ),
      child: Row(children: [
        IconButton(tooltip: 'Jour précédent', onPressed: () => _decaler(-1), icon: const Icon(Icons.chevron_left_rounded, color: fkMarine)),
        Expanded(
          child: InkWell(
            onTap: _choisirDate,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                Text(_estAujourdhui ? "Aujourd'hui" : 'Journée du', style: const TextStyle(fontSize: 12, color: finGris, fontWeight: FontWeight.w600)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.calendar_month_rounded, size: 18, color: fkBleuVif),
                  const SizedBox(width: 7),
                  Text(dateFr(dateIso(_jour)), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: fkMarine)),
                ]),
              ]),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Jour suivant',
          onPressed: _estAujourdhui ? null : () => _decaler(1),
          icon: Icon(Icons.chevron_right_rounded, color: _estAujourdhui ? Colors.black26 : fkMarine),
        ),
      ]),
    );
  }

  Widget _tableauEncaissements(List<Map<String, dynamic>> versements) {
    return FkTableau(
      colonnes: const ['Étudiant', 'Mode', 'Heure', 'N° de reçu', 'Montant', 'État', 'Reçu'],
      poids: const [4, 2, 1, 3, 2, 2, 1],
      largeurMin: 640,
      vide: 'Aucun encaissement à la caisse ce jour-là.',
      lignes: [
        for (final v in versements)
          [
            fkCell('${v['prenoms'] ?? ''} ${v['nom'] ?? ''}'.trim(), gras: true),
            fkCell(_libMode(v['mode'])),
            fkCell(_heure(v['date'])),
            fkCell('${v['numero_recu'] ?? '—'}'),
            fkCell(fcfa(v['montant']), gras: true),
            v['cloture_id'] != null ? FkEtiquette.vert('Clôturé') : FkEtiquette.orange('À clôturer'),
            InkWell(
              onTap: () => ouvrirRecu(context, v['id']),
              child: const Padding(padding: EdgeInsets.all(2), child: Icon(Icons.receipt_long_rounded, color: fkBleuVif, size: 22)),
            ),
          ],
      ],
    );
  }

  Widget _tableauClotures() {
    return FkTableau(
      colonnes: const ['Date', 'Caissier', 'Attendu', 'Compté', 'Écart', 'Note'],
      poids: const [2, 3, 2, 2, 2, 4],
      largeurMin: 640,
      vide: 'Aucune clôture enregistrée.',
      lignes: [
        for (final c in _clotures)
          [
            fkCell(dateFr(c['date_caisse']), gras: true),
            fkCell('${c['caissier_nom'] ?? c['caissier'] ?? ''}'),
            fkCell(fcfa(c['attendu_especes'])),
            fkCell(fcfa(c['compte_especes'])),
            finNum(c['ecart']) == 0
                ? FkEtiquette.vert('Caisse juste')
                : FkEtiquette.rouge('${finNum(c['ecart']) > 0 ? '+' : ''}${fcfa(c['ecart'])}'),
            fkCell('${c['note'] ?? ''}'.isEmpty ? '—' : '${c['note']}'),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final versements = _liste(d?['versements']);
    final acl = Map<String, dynamic>.from((d?['a_cloturer'] ?? {}) as Map);
    final nbOuverts = finNum(d?['nb_a_cloturer']).round();
    final parMode = Map<String, dynamic>.from((acl['par_mode'] ?? {}) as Map);
    final cloturee = versements.isNotEmpty && nbOuverts == 0;
    num totalJour = 0;
    for (final v in versements) {
      totalJour += finNum(v['montant']);
    }

    final String etat = versements.isEmpty ? 'Aucun encaissement' : (cloturee ? 'Clôturée' : 'Ouverte');
    final Color etatCouleur = cloturee ? finVert : (versements.isEmpty ? finGris : finOrange);
    final Color etatFond = cloturee ? const Color(0xFFD9F3E2) : (versements.isEmpty ? const Color(0xFFE9EEF5) : const Color(0xFFFFEFD1));

    return Scaffold(
      backgroundColor: fkFond,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: fkMarine,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        title: const Text('Caisse du jour et clôture', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      ),
      body: (_charge && d == null)
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _recharger,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  FkEntete(
                    icone: Icons.point_of_sale_rounded,
                    titre: 'Caisse du jour',
                    sousTitre: 'Tes encaissements de la journée et la clôture de ta caisse',
                    libelleBouton: _estAujourdhui ? 'Nouvel encaissement' : null,
                    iconeBouton: Icons.add_card_rounded,
                    onBouton: _nouvelEncaissement,
                  ),
                  const SizedBox(height: 16),
                  _barreDate(),
                  if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_erreur!, style: const TextStyle(color: finRouge, fontWeight: FontWeight.w700))),
                  const SizedBox(height: 14),
                  FkRangeeKpi(cartes: [
                    FkKpi(icone: Icons.payments_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Espèces à remettre', valeur: fcfa(acl['attendu_especes']), note: 'à clôturer'),
                    FkKpi(icone: Icons.account_balance_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: 'Autres modes', valeur: fcfa(acl['autres_modes']), note: 'virement, chèque, mobile'),
                    FkKpi(icone: Icons.receipt_long_rounded, couleur: const Color(0xFF6D4AFF), fond: const Color(0xFFEDE6FF), titre: 'Encaissements du jour', valeur: '${versements.length}', note: 'Total : ${fcfa(totalJour)}'),
                    FkKpi(icone: cloturee ? Icons.lock_rounded : Icons.lock_open_rounded, couleur: etatCouleur, fond: etatFond, titre: 'État de la caisse', valeur: etat, note: nbOuverts > 0 ? '$nbOuverts à clôturer' : null),
                  ]),
                  const SizedBox(height: 16),
                  FkPanneau(
                    titre: 'Clôture de la journée',
                    icone: Icons.lock_clock_rounded,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (parMode.isNotEmpty) ...[
                        const Text('Répartition par mode de paiement', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: finTexte)),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 6, children: [
                          for (final e in parMode.entries) FkEtiquette.bleu('${_libMode(e.key)} : ${fcfa(e.value)}'),
                        ]),
                        const SizedBox(height: 14),
                      ],
                      if (cloturee)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: const Color(0xFFD9F3E2), borderRadius: BorderRadius.circular(10)),
                          child: const Row(children: [
                            Icon(Icons.lock_rounded, color: finVert),
                            SizedBox(width: 10),
                            Expanded(child: Text('Journée clôturée : tous tes encaissements du jour sont verrouillés.', style: TextStyle(color: Color(0xFF166534), fontWeight: FontWeight.w700))),
                          ]),
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: fkBleuVif,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: nbOuverts > 0 ? _cloturer : null,
                            icon: const Icon(Icons.lock_clock_rounded, size: 20),
                            label: Text(
                              nbOuverts > 0 ? 'Clôturer ma caisse ($nbOuverts encaissement${nbOuverts > 1 ? 's' : ''})' : 'Aucun encaissement à clôturer',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  FkPanneau(
                    titre: 'Mes encaissements',
                    icone: Icons.receipt_long_rounded,
                    padding: EdgeInsets.zero,
                    child: _tableauEncaissements(versements),
                  ),
                  if (FinDroits.peut('clotures')) ...[
                    const SizedBox(height: 16),
                    FkPanneau(
                      titre: 'Clôtures des 30 derniers jours',
                      icone: Icons.history_rounded,
                      padding: EdgeInsets.zero,
                      action: _totalEcarts == 0
                          ? FkEtiquette.vert('Écarts : 0 FCFA')
                          : FkEtiquette.rouge('Écarts : ${_totalEcarts > 0 ? '+' : ''}${fcfa(_totalEcarts)}'),
                      child: _tableauClotures(),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
