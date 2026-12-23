// lib/admin/admin_finances_etudiants.dart
// Étudiants & comptes (d'après la maquette) : chiffres clés, liste des étudiants à gauche,
// fiche financière de l'étudiant choisi à droite (4 onglets). Encaissement, remises, relances
// et blocage de l'accès aux notes se font depuis la fiche.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';

class AdminFinancesEtudiants extends StatefulWidget {
  final String? annee;
  const AdminFinancesEtudiants({super.key, required this.annee});
  @override
  State<AdminFinancesEtudiants> createState() => _AdminFinancesEtudiantsState();
}

class _AdminFinancesEtudiantsState extends State<AdminFinancesEtudiants> {
  List<Map<String, dynamic>> _tous = [];
  bool _charge = true;
  String? _erreur;
  String _onglet = 'tous';
  String? _filiere;
  String? _niveau;
  String _q = '';
  int _page = 0;
  dynamic _selId;
  static const int _parPage = 6;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  Future<void> _recharger() async {
    final r = await FinanceService.etudiants(annee: widget.annee);
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (r['success'] == true) {
        _tous = ((r['data'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _erreur = null;
        if (_selId == null && _tous.isNotEmpty) _selId = _tous.first['id'];
      } else {
        _erreur = '${r['message']}';
      }
    });
  }

  bool _enRetard(Map<String, dynamic> e) => finNum(e['montant_en_retard']) > 0;

  List<Map<String, dynamic>> get _vues {
    final q = _q.trim().toLowerCase();
    return _tous.where((e) {
      if (_filiere != null && '${e['filiere_nom']}' != _filiere) return false;
      if (_niveau != null && '${e['niveau']}' != _niveau) return false;
      if (q.isNotEmpty && !'${e['nom']} ${e['prenoms']} ${e['matricule']}'.toLowerCase().contains(q)) return false;
      if (_onglet == 'a_jour') return e['statut'] == 'a_jour';
      if (_onglet == 'en_retard') return _enRetard(e);
      return true;
    }).toList();
  }

  void _exporter() {
    final b = StringBuffer('Matricule;Nom;Prénoms;Filière;Niveau;Total dû;Payé;Reste;En retard;Statut\n');
    for (final e in _vues) {
      b.writeln([
        e['matricule'], e['nom'], e['prenoms'], e['filiere_nom'], e['niveau'],
        finNum(e['total_du']).round(), finNum(e['paye']).round(), finNum(e['reste']).round(),
        finNum(e['montant_en_retard']).round(), libelleStatut('${e['statut']}'),
      ].map((x) => '${x ?? ''}'.replaceAll(';', ',')).join(';'));
    }
    Clipboard.setData(ClipboardData(text: b.toString()));
    finMessage(context, 'Liste copiée (${_vues.length} étudiants). Colle-la dans Excel.');
  }

  Future<void> _filtres() async {
    final filieres = _tous.map((e) => '${e['filiere_nom'] ?? ''}').where((x) => x.isNotEmpty).toSet().toList()..sort();
    final niveaux = _tous.map((e) => '${e['niveau'] ?? ''}').where((x) => x.isNotEmpty).toSet().toList()..sort();
    String? f = _filiere;
    String? n = _niveau;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: const Text('Filtres'),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FkSelect<String>(libelle: 'Filière', valeur: f ?? '__tous__', options: ['__tous__', ...filieres], texte: (v) => v == '__tous__' ? 'Toutes les filières' : v, onChange: (v) => setS(() => f = v == '__tous__' ? null : v)),
              const SizedBox(height: 12),
              FkSelect<String>(libelle: 'Niveau', valeur: n ?? '__tous__', options: ['__tous__', ...niveaux], texte: (v) => v == '__tous__' ? 'Tous niveaux' : v, onChange: (v) => setS(() => n = v == '__tous__' ? null : v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Appliquer')),
          ],
        ),
      ),
    );
    if (ok == true) {
      setState(() {
        _filiere = f;
        _niveau = n;
        _page = 0;
      });
    }
  }

  Future<void> _ouvrir(Map<String, dynamic> e, bool large) async {
    if (large) {
      setState(() {
        _selId = e['id'];
      });
      return;
    }
    bool change = false;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: fkFond,
          appBar: AppBar(backgroundColor: Colors.white, foregroundColor: finTexte, elevation: 0, title: Text('${e['prenoms'] ?? ''} ${e['nom'] ?? ''}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            _PanneauEtudiant(etudiantId: e['id'], annee: widget.annee, onChange: () => change = true),
          ]),
        ),
      ),
    );
    if (change) _recharger();
  }

  @override
  Widget build(BuildContext context) {
    if (_charge) return const Center(child: CircularProgressIndicator());
    final aPercevoir = _tous.fold<num>(0, (s, e) => s + finNum(e['total_du']));
    final encaisse = _tous.fold<num>(0, (s, e) => s + finNum(e['paye']));
    final reste = _tous.fold<num>(0, (s, e) => s + finNum(e['reste']));
    final retard = _tous.where(_enRetard).length;
    return Container(
      color: fkFond,
      child: LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 1000;
        final liste = _panneauListe(large);
        return ListView(padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
          FkEntete(
            icone: Icons.groups_rounded,
            titre: 'Étudiants & comptes',
            sousTitre: 'Consultez et gérez la situation financière des étudiants. Année ${widget.annee ?? ''}.',
            libelleBouton: 'Exporter la liste',
            iconeBouton: Icons.download_rounded,
            onBouton: _exporter,
          ),
          if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_erreur!, style: const TextStyle(color: finRouge))),
          const SizedBox(height: 16),
          FkRangeeKpi(cartes: [
            FkKpi(icone: Icons.account_balance_wallet_rounded, couleur: fkBleuVif, fond: const Color(0xFFDCEBFF), titre: 'Total à percevoir', valeur: fcfa(aPercevoir)),
            FkKpi(icone: Icons.check_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Total encaissé', valeur: fcfa(encaisse), progression: aPercevoir > 0 ? (encaisse / aPercevoir).toDouble() : null),
            FkKpi(icone: Icons.schedule_rounded, couleur: finOrange, fond: const Color(0xFFFFEBC9), titre: 'Reste à recouvrer', valeur: fcfa(reste)),
            FkKpi(icone: Icons.warning_rounded, couleur: const Color(0xFF8B3DFF), fond: const Color(0xFFE9E0FF), titre: 'Étudiants en retard', valeur: '$retard', note: 'sur ${_tous.length} étudiants'),
          ]),
          const SizedBox(height: 16),
          if (large)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 400, child: liste),
              const SizedBox(width: 16),
              Expanded(
                child: _selId == null
                    ? const FkPanneau(titre: 'Fiche étudiant', icone: Icons.person_rounded, child: Text('Choisis un étudiant dans la liste.', style: TextStyle(color: finGris)))
                    : _PanneauEtudiant(key: ValueKey('$_selId-${widget.annee}'), etudiantId: _selId, annee: widget.annee, onChange: _recharger),
              ),
            ])
          else
            liste,
        ]);
      }),
    );
  }

  Widget _panneauListe(bool large) {
    final tous = _vues;
    final pages = (tous.length / _parPage).ceil().clamp(1, 9999);
    final page = _page.clamp(0, pages - 1);
    final vue = tous.skip(page * _parPage).take(_parPage).toList();
    final nbJour = _tous.where((e) => e['statut'] == 'a_jour').length;
    final nbRetard = _tous.where(_enRetard).length;
    Widget onglet(String code, String t) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() {
              _onglet = code;
              _page = 0;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(color: _onglet == code ? fkBleuVif : const Color(0xFFE8EFFB), borderRadius: BorderRadius.circular(8)),
              child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _onglet == code ? Colors.white : fkMarine)),
            ),
          ),
        );
    final numeros = <int>{0, pages - 1, page - 1, page, page + 1}.where((p) => p >= 0 && p < pages).toList()..sort();
    final boutons = <Widget>[];
    for (var i = 0; i < numeros.length; i++) {
      if (i > 0 && numeros[i] - numeros[i - 1] > 1) boutons.add(const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('…')));
      final p = numeros[i];
      boutons.add(InkWell(
        onTap: () => setState(() => _page = p),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: p == page ? fkBleuVif : Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: fkBordure)),
          child: Text('${p + 1}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p == page ? Colors.white : fkMarine)),
        ),
      ));
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: fkBordure)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: TextField(
              onChanged: (v) => setState(() {
                _q = v;
                _page = 0;
              }),
              decoration: fkDeco(indice: 'Rechercher un étudiant…', icone: Icons.search_rounded),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _filtres,
            icon: Icon(Icons.tune_rounded, size: 17, color: (_filiere != null || _niveau != null) ? fkBleuVif : fkMarine),
            label: Text('Filtres', style: TextStyle(color: (_filiere != null || _niveau != null) ? fkBleuVif : fkMarine, fontWeight: FontWeight.w700)),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14), side: const BorderSide(color: fkBordure)),
          ),
        ]),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            onglet('tous', 'Tous (${_tous.length})'),
            onglet('a_jour', 'À jour ($nbJour)'),
            onglet('en_retard', 'En retard ($nbRetard)'),
          ]),
        ),
        const SizedBox(height: 8),
        if (vue.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Aucun étudiant.', style: TextStyle(color: finGris)))),
        for (final e in vue) _ligne(e, large),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          InkWell(onTap: page > 0 ? () => setState(() => _page = page - 1) : null, child: Icon(Icons.chevron_left_rounded, color: page > 0 ? fkMarine : finGris)),
          ...boutons,
          InkWell(onTap: page < pages - 1 ? () => setState(() => _page = page + 1) : null, child: Icon(Icons.chevron_right_rounded, color: page < pages - 1 ? fkMarine : finGris)),
        ]),
      ]),
    );
  }

  Widget _ligne(Map<String, dynamic> e, bool large) {
    final choisi = large && '${e['id']}' == '$_selId';
    final statut = '${e['statut']}';
    final Widget pastille = _enRetard(e)
        ? FkEtiquette.rouge('● En retard')
        : (statut == 'a_jour' ? FkEtiquette.vert('✔ À jour') : (statut == 'partiel' ? FkEtiquette.orange('● Partiel') : FkEtiquette.gris(libelleStatut(statut))));
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _ouvrir(e, large),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: choisi ? const Color(0xFFE9F1FF) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: choisi ? fkBleuVif : fkBordure, width: choisi ? 1.6 : 1),
          ),
          child: Row(children: [
            _Avatar(_initiales(e), 38, url: '${e['photo_carte_url'] ?? ''}'),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text('${'${e['nom'] ?? ''}'.toUpperCase()} ${e['prenoms'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: fkMarine))),
                  if (e['bloque'] == true) const Padding(padding: EdgeInsets.only(left: 5), child: Icon(Icons.lock_rounded, size: 14, color: finRouge)),
                ]),
                Text('${e['niveau'] ?? ''} • ${e['filiere_nom'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: finGris)),
              ]),
            ),
            const SizedBox(width: 6),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(finNum(e['reste']) > 0 ? fcfa(e['reste']) : 'Soldé', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: finNum(e['reste']) > 0 ? finTexte : finVert)),
              const SizedBox(height: 3),
              pastille,
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String texte;
  final double taille;
  final String? url; // photo d'identité (carte scolaire), pas la photo de profil du compte
  const _Avatar(this.texte, this.taille, {this.url});
  @override
  Widget build(BuildContext context) {
    final initiales = Container(
      width: taille,
      height: taille,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: [Color(0xFF3B82F6), fkMarine], begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Text(texte, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: taille * 0.34)),
    );
    if (url == null || url!.isEmpty) return initiales;
    return ClipOval(
      child: SizedBox(
        width: taille,
        height: taille,
        child: Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => initiales),
      ),
    );
  }
}

/// Logo d'un moyen de paiement : dépose l'image dans assets/images/paiement/<mode>.png
/// (ex. orange_money.png). Sans image, une icône de remplacement s'affiche.
class _TuileMoyen extends StatelessWidget {
  final String mode;
  final String libelle;
  final IconData icone;
  final Color couleur;
  final VoidCallback? onTap;
  const _TuileMoyen({required this.mode, required this.libelle, required this.icone, required this.couleur, this.onTap});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: fkBordure)),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(
              height: 40,
              child: Image.asset('assets/images/paiement/$mode.png', fit: BoxFit.contain, errorBuilder: (_, __, ___) => Icon(icone, color: couleur, size: 32)),
            ),
            const SizedBox(height: 5),
            Text(libelle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fkMarine)),
          ]),
        ),
      ),
    );
  }
}

String _initiales(Map<String, dynamic> e) {
  final p = ('${e['prenoms'] ?? ''}').trim();
  final n = ('${e['nom'] ?? ''}').trim();
  return ((p.isEmpty ? '' : p[0]) + (n.isEmpty ? '' : n[0])).toUpperCase();
}

// ═══ Fiche financière d'un étudiant (panneau de droite) ═══════
class _PanneauEtudiant extends StatefulWidget {
  final dynamic etudiantId;
  final String? annee;
  final VoidCallback onChange;
  const _PanneauEtudiant({super.key, required this.etudiantId, required this.annee, required this.onChange});
  @override
  State<_PanneauEtudiant> createState() => _PanneauEtudiantState();
}

class _PanneauEtudiantState extends State<_PanneauEtudiant> {
  Map<String, dynamic>? _d;
  bool _charge = true;
  String? _erreur;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  Future<void> _recharger() async {
    final r = await FinanceService.detailEtudiant(widget.etudiantId, widget.annee);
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

  void _modifie() {
    widget.onChange();
    _recharger();
  }

  Map<String, dynamic> get _etu => Map<String, dynamic>.from(_d!['etudiant'] as Map);
  Map<String, dynamic> get _sit => Map<String, dynamic>.from(_d!['situation'] as Map);
  List<Map<String, dynamic>> _liste(String k) => ((_d![k] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _changerPhoto() async {
    try {
      final p = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80, maxWidth: 900);
      if (p == null) return;
      final octets = await p.readAsBytes();
      final r = await FinanceService.envoyerPhotoCarte(widget.etudiantId, octets, p.name);
      if (!mounted) return;
      finMessage(context, r['success'] == true ? "Photo d'identité enregistrée (elle ne change pas la photo de profil)." : '${r['message']}', erreur: r['success'] != true);
      if (r['success'] == true) _modifie();
    } catch (_) {
      if (mounted) finMessage(context, "Impossible de lire l'image.", erreur: true);
    }
  }

  Future<void> _encaisser({String? mode}) async {
    final id = await finFeuille<dynamic>(context, titre: mode == null ? 'Encaisser un paiement' : 'Encaisser — ${kModes[mode] ?? mode}', contenu: (c) => FinFormEncaisser(etudiantId: widget.etudiantId, reste: finNum(_sit['reste']), annee: widget.annee, modeFixe: mode));
    if (id == null) return;
    _modifie();
    if (!mounted) return;
    final voir = await finConfirmer(context, 'Paiement enregistré', 'Veux-tu afficher le reçu ?', oui: 'Voir le reçu');
    if (voir && mounted) await ouvrirRecu(context, id);
  }

  Future<void> _remise() async {
    final montant = TextEditingController();
    final motif = TextEditingController();
    final ok = await finFeuille<bool>(context, titre: 'Accorder une remise ou une bourse', contenu: (c) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('La remise réduit le total que cet étudiant doit payer.', style: TextStyle(fontSize: 12.5, color: finGris)),
        const SizedBox(height: 10),
        FkChamp(libelle: 'Montant de la remise', controller: montant, type: TextInputType.number, suffixe: 'FCFA'),
        const SizedBox(height: 10),
        FkChamp(libelle: 'Motif (bourse, fratrie, geste commercial…)', controller: motif),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: () async {
              final m = int.tryParse(montant.text.replaceAll(RegExp(r'\s'), '')) ?? 0;
              if (m <= 0) {
                finMessage(c, 'Saisis un montant.', erreur: true);
                return;
              }
              final r = await FinanceService.ajouterRemise(widget.etudiantId, m, motif.text.trim(), annee: widget.annee);
              if (!c.mounted) return;
              if (r['success'] == true) {
                Navigator.pop(c, true);
              } else {
                finMessage(c, '${r['message']}', erreur: true);
              }
            },
            child: const Text('Enregistrer la remise'),
          ),
        ),
      ]);
    });
    if (ok == true) _modifie();
  }

  Future<void> _basculerBlocage() async {
    final bloque = _sit['bloque'] == true;
    if (!bloque) {
      final oui = await finConfirmer(context, "Bloquer l'accès aux notes ?", "${_etu['prenoms']} ${_etu['nom']} et ses parents ne verront plus les notes ni le bulletin.", oui: 'Bloquer', danger: true);
      if (!oui) return;
    }
    final r = await FinanceService.blocage([widget.etudiantId], !bloque, motif: 'Scolarité à régulariser');
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, bloque ? 'Accès rétabli.' : 'Accès aux notes bloqué.');
      _modifie();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _annuler(Map<String, dynamic> v) async {
    final motif = TextEditingController();
    final oui = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Annuler ce versement ?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${fcfa(v['montant'])} · ${dateFr(v['created_at'])}'),
          const SizedBox(height: 10),
          TextField(controller: motif, decoration: fkDeco(indice: "Motif de l'annulation (obligatoire)")),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Retour')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: finRouge), onPressed: () => Navigator.pop(c, true), child: const Text('Annuler le versement')),
        ],
      ),
    );
    final texte = motif.text.trim();
    if (oui != true) return;
    if (texte.isEmpty) {
      if (mounted) finMessage(context, 'Le motif est obligatoire.', erreur: true);
      return;
    }
    final r = await FinanceService.annulerVersement(v['id'], texte);
    if (!mounted) return;
    if (r['success'] == true) {
      _modifie();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _supprimerRemise(Map<String, dynamic> r0) async {
    final oui = await finConfirmer(context, 'Retirer cette remise ?', '${fcfa(r0['montant'])} sera de nouveau à payer.', oui: 'Retirer', danger: true);
    if (!oui) return;
    final r = await FinanceService.supprimerRemise(r0['id']);
    if (!mounted) return;
    if (r['success'] == true) {
      _modifie();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _relancer() async {
    await ouvrirRelance(context, ids: [widget.etudiantId], nb: 1, annee: widget.annee);
    _modifie();
  }

  Future<void> _dernierRecu() async {
    final v = _liste('versements').where((x) => x['statut'] == 'reussi').toList();
    if (v.isEmpty) {
      finMessage(context, "Aucun versement à imprimer.", erreur: true);
      return;
    }
    await ouvrirRecu(context, v.first['id']);
  }

  // ── Affichage ────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_charge) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
    if (_d == null) return Padding(padding: const EdgeInsets.all(20), child: Text(_erreur ?? 'Erreur', style: const TextStyle(color: finRouge)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _entete(),
      const SizedBox(height: 12),
      _onglets(),
      const SizedBox(height: 12),
      if (_tab == 0) _situation(),
      if (_tab == 1) _historique(),
      if (_tab == 2) _blocages(),
      if (_tab == 3) _infos(),
      const SizedBox(height: 12),
      FkInfo("Si le paiement n'est pas effectué, les notes et bulletins de cet étudiant pourront être bloqués."),
    ]);
  }

  DateTime? _depuis() {
    DateTime? min;
    for (final l in ((_sit['lignes'] as List?) ?? const [])) {
      for (final t in ((l as Map)['tranches'] as List? ?? const [])) {
        final m = Map<String, dynamic>.from(t as Map);
        if (m['statut'] == 'en_retard') {
          final d = DateTime.tryParse('${m['echeance'] ?? ''}');
          if (d != null && (min == null || d.isBefore(min))) min = d;
        }
      }
    }
    return min;
  }

  Widget _entete() {
    final e = _etu;
    final s = _sit;
    final retard = finNum(s['montant_en_retard']);
    final bloque = s['bloque'] == true;
    final depuis = _depuis();
    final jours = depuis == null ? null : DateTime.now().difference(depuis).inDays;
    final identite = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Stack(children: [
        _Avatar(_initiales(e), 74, url: '${e['photo_carte_url'] ?? ''}'),
        if (FinDroits.peut('inscrire'))
          Positioned(
            right: 0,
            bottom: 0,
            child: InkWell(
              onTap: _changerPhoto,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(color: fkBleuVif, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                child: const Icon(Icons.photo_camera_rounded, size: 14, color: Colors.white),
              ),
            ),
          ),
      ]),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${'${e['nom'] ?? ''}'.toUpperCase()} ${e['prenoms'] ?? ''}', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: fkMarine)),
            FkEtiquette.bleu('Matricule : ${e['matricule'] ?? '—'}'),
          ]),
          const SizedBox(height: 6),
          Text('Filière : ${e['filiere_nom'] ?? '—'}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          Text('Niveau : ${e['niveau'] ?? '—'}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        ]),
      ),
    ]);
    final Widget alerte;
    if (retard > 0) {
      alerte = Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFFFE4E4), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF5B5B5))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const Row(children: [
            Icon(Icons.error_rounded, color: finRouge, size: 20),
            SizedBox(width: 6),
            Expanded(child: Text('Étudiant en retard de paiement', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFB91C1C)))),
          ]),
          const SizedBox(height: 4),
          Text('Montant dû : ${fcfa(retard)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          if (depuis != null) Text('Depuis : ${dateFr(depuis.toIso8601String())} ($jours jours)', style: const TextStyle(fontSize: 12.5)),
          if (FinDroits.peut('relances')) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _relancer,
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('Envoyer un rappel'),
              style: OutlinedButton.styleFrom(foregroundColor: finRouge, backgroundColor: Colors.white, side: const BorderSide(color: Color(0xFFF5B5B5))),
            ),
          ],
        ]),
      );
    } else if (bloque) {
      alerte = Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFFFE4E4), borderRadius: BorderRadius.circular(12)),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.lock_rounded, color: finRouge, size: 20), SizedBox(width: 6), Text('Accès aux notes bloqué', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFB91C1C)))]),
      );
    } else {
      alerte = Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFD9F3E2), borderRadius: BorderRadius.circular(12)),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.check_circle_rounded, color: finVert, size: 20), SizedBox(width: 6), Text('Aucun retard de paiement', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF166534)))]),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: fkBordure)),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= 720) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: identite), const SizedBox(width: 14), SizedBox(width: 270, child: alerte)]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [identite, const SizedBox(height: 12), alerte]);
      }),
    );
  }

  Widget _onglets() {
    const noms = [
      [Icons.credit_card_rounded, 'Situation financière'],
      [Icons.history_rounded, 'Historique des paiements'],
      [Icons.lock_outline_rounded, 'Blocages & Notes'],
      [Icons.info_outline_rounded, 'Informations'],
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (var i = 0; i < noms.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => setState(() => _tab = i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: BoxDecoration(
                  color: _tab == i ? fkBleuVif : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _tab == i ? fkBleuVif : fkBordure),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(noms[i][0] as IconData, size: 18, color: _tab == i ? Colors.white : fkMarine),
                  const SizedBox(width: 7),
                  Text(noms[i][1] as String, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _tab == i ? Colors.white : fkMarine)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  // ── Onglet 1 : situation financière ──────────────────────────
  Widget _situation() {
    final s = _sit;
    final lignes = ((s['lignes'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final insc = finNum(s['frais_inscription']);
    final paye = finNum(s['paye']);
    final etu = _etu;
    final scolarite = lignes.fold<num>(0, (t, l) => t + finNum(l['montant_total']));
    Widget rangee(String t, String v, {Widget? fin, bool gras = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE5ECF6)))),
          child: Row(children: [
            Expanded(child: Text(t, style: TextStyle(fontSize: 13.5, fontWeight: gras ? FontWeight.w800 : FontWeight.w600))),
            Text(v, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
            SizedBox(width: 26, child: fin == null ? null : Align(alignment: Alignment.centerRight, child: fin)),
          ]),
        );
    const ok = Icon(Icons.check_circle_rounded, color: finVert, size: 19);
    const mal = Icon(Icons.error_rounded, color: finRouge, size: 19);
    final detail = Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: fkBordure)),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Détail des frais', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: fkMarine)),
        const SizedBox(height: 6),
        if (lignes.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Aucun frais ne correspond à cet étudiant dans la grille.', style: TextStyle(color: finGris))),
        if (insc > 0) rangee("Frais d'inscription", fcfa(insc), fin: paye >= insc ? ok : null),
        if (lignes.isNotEmpty) rangee('Frais de scolarité (${etu['niveau'] ?? ''})', fcfa(scolarite), gras: false),
        for (final l in lignes)
          for (final t in ((l['tranches'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)))
            rangee(
              'Tranche ${t['numero']} (${_libTranche('${t['statut']}')})${t['echeance'] == null ? '' : ' · ${dateFr(t['echeance'])}'}',
              fcfa(t['montant']),
              fin: t['statut'] == 'payee' ? ok : (t['statut'] == 'en_retard' ? mal : null),
            ),
        if (finNum(s['remises']) > 0) rangee('Remises accordées', '- ${fcfa(s['remises'])}'),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFDCEBFF), borderRadius: BorderRadius.circular(8)),
          child: Row(children: [
            const Expanded(child: Text('Reste à payer', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: fkMarine))),
            Text(fcfa(s['reste']), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: fkMarine)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Payé : ${fcfa(s['paye'])} sur ${fcfa(s['net_a_payer'])}${finNum(s['montant_en_retard']) > 0 ? ' · dont en retard : ${fcfa(s['montant_en_retard'])}' : ''}',
              style: const TextStyle(fontSize: 12.5, color: finGris)),
        ),
      ]),
    );
    final peutEncaisser = FinDroits.peut('encaisser');
    Widget moyen(String mode, IconData i, Color c, String t) => _TuileMoyen(mode: mode, libelle: t, icone: i, couleur: c, onTap: peutEncaisser ? () => _encaisser(mode: mode) : null);
    final droite = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (peutEncaisser)
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: fkBordure)),
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Moyens de paiement', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: fkMarine)),
            const SizedBox(height: 10),
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 8, crossAxisSpacing: 8, mainAxisExtent: 84),
              children: [
                moyen('orange_money', Icons.smartphone_rounded, finOrange, 'Orange Money'),
                moyen('moov_money', Icons.phone_android_rounded, fkBleuVif, 'Moov Money'),
                moyen('especes', Icons.payments_rounded, const Color(0xFFE0A100), 'Espèces'),
                moyen('virement', Icons.account_balance_rounded, fkMarine, 'Virement'),
              ],
            ),
          ]),
        ),
      if (peutEncaisser) const SizedBox(height: 12),
      Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: fkBordure)),
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Actions rapides', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: fkMarine)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (peutEncaisser) _action(Icons.add_card_rounded, 'Enregistrer un paiement', () => _encaisser()),
            if (FinDroits.peut('blocage')) _action(_sit['bloque'] == true ? Icons.lock_open_rounded : Icons.block_rounded, _sit['bloque'] == true ? "Rétablir l'accès" : 'Bloquer les notes', _basculerBlocage),
            if (FinDroits.peut('recu')) _action(Icons.print_rounded, 'Imprimer le reçu', _dernierRecu),
            if (FinDroits.peut('remises')) _action(Icons.percent_rounded, 'Accorder une remise', _remise),
            if (FinDroits.peut('relances') && finNum(s['reste']) > 0) _action(Icons.notifications_active_rounded, 'Relancer', _relancer),
          ]),
        ]),
      ),
    ]);
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 760) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 11, child: detail), const SizedBox(width: 12), Expanded(flex: 9, child: droite)]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [detail, const SizedBox(height: 12), droite]);
    });
  }

  String _libTranche(String s) {
    switch (s) {
      case 'payee':
        return 'payée';
      case 'partielle':
        return 'partielle';
      case 'en_retard':
        return 'due';
      default:
        return 'à venir';
    }
  }

  Widget _action(IconData i, String t, VoidCallback f) => SizedBox(
        width: 128,
        child: OutlinedButton(
          onPressed: f,
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6), side: const BorderSide(color: fkBleuVif), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 22, color: fkBleuVif),
            const SizedBox(height: 5),
            Text(t, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fkMarine)),
          ]),
        ),
      );

  // ── Onglet 2 : historique ────────────────────────────────────
  Widget _historique() {
    final versements = _liste('versements');
    final remises = _liste('remises');
    final relances = _liste('relances');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FkPanneau(
        titre: 'Historique des paiements',
        icone: Icons.history_rounded,
        child: versements.isEmpty
            ? const Text('Aucun versement.', style: TextStyle(color: finGris))
            : Column(children: [
                for (final v in versements)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE5ECF6)))),
                    child: Row(children: [
                      Icon(v['statut'] == 'reussi' ? Icons.check_circle_rounded : (v['statut'] == 'annule' ? Icons.cancel_rounded : Icons.schedule_rounded),
                          color: v['statut'] == 'reussi' ? finVert : (v['statut'] == 'annule' ? finRouge : finOrange)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(fcfa(v['montant']), style: TextStyle(fontWeight: FontWeight.w800, decoration: v['statut'] == 'annule' ? TextDecoration.lineThrough : null)),
                          Text('${v['mode_label'] ?? v['mode']} · ${dateFr(v['created_at'])}${v['numero_recu'] == null ? '' : ' · ${v['numero_recu']}'}', style: const TextStyle(fontSize: 12, color: finGris)),
                          if (v['statut'] == 'annule') Text('Annulé : ${v['motif_annulation'] ?? ''}', style: const TextStyle(fontSize: 12, color: finRouge)),
                          if (v['statut'] == 'en_attente') const Text('En attente de confirmation', style: TextStyle(fontSize: 12, color: finOrange)),
                        ]),
                      ),
                      if (v['statut'] == 'reussi') ...[
                        IconButton(tooltip: 'Reçu', icon: const Icon(Icons.receipt_long_rounded, color: fkBleuVif), onPressed: () => ouvrirRecu(context, v['id'])),
                        if (FinDroits.peut('annuler')) IconButton(tooltip: 'Annuler', icon: const Icon(Icons.undo_rounded, color: finRouge, size: 20), onPressed: () => _annuler(v)),
                      ],
                    ]),
                  ),
              ]),
      ),
      if (remises.isNotEmpty) ...[
        const SizedBox(height: 12),
        FkPanneau(
          titre: 'Remises et bourses',
          icone: Icons.percent_rounded,
          child: Column(children: [
            for (final r in remises)
              Row(children: [
                Expanded(child: Text('${fcfa(r['montant'])}${(r['motif'] ?? '').toString().isEmpty ? '' : ' · ${r['motif']}'}')),
                if (FinDroits.peut('remises')) IconButton(icon: const Icon(Icons.delete_outline_rounded, color: finRouge, size: 20), onPressed: () => _supprimerRemise(r)),
              ]),
          ]),
        ),
      ],
      if (relances.isNotEmpty) ...[
        const SizedBox(height: 12),
        FkPanneau(
          titre: 'Dernières relances',
          icone: Icons.notifications_active_rounded,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final r in relances)
              Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('${dateFr(r['created_at'])} · ${((r['canaux'] as List?) ?? const []).join(', ')}', style: const TextStyle(fontSize: 12.5, color: finGris))),
          ]),
        ),
      ],
    ]);
  }

  // ── Onglet 3 : blocages & notes ──────────────────────────────
  Widget _blocages() {
    final s = _sit;
    final bloque = s['bloque'] == true;
    return FkPanneau(
      titre: 'Blocages & Notes',
      icone: Icons.lock_outline_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(bloque ? Icons.lock_rounded : Icons.lock_open_rounded, color: bloque ? finRouge : finVert, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              bloque ? "Accès aux notes et au bulletin bloqué${(s['motif_blocage'] ?? '').toString().isEmpty ? '' : ' : ${s['motif_blocage']}'}" : 'Accès aux notes et au bulletin ouvert.',
              style: TextStyle(fontWeight: FontWeight.w800, color: bloque ? finRouge : const Color(0xFF166534)),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        const Text("Quand l'accès est bloqué, l'étudiant et ses parents ne voient plus les notes ni le bulletin tant que la scolarité n'est pas régularisée.", style: TextStyle(fontSize: 13, color: finGris)),
        if (FinDroits.peut('blocage')) ...[
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _basculerBlocage,
            icon: Icon(bloque ? Icons.lock_open_rounded : Icons.lock_rounded, size: 18),
            label: Text(bloque ? "Rétablir l'accès" : 'Bloquer les notes'),
            style: FilledButton.styleFrom(backgroundColor: bloque ? finVert : finRouge, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
          ),
        ],
      ]),
    );
  }

  // ── Onglet 4 : informations ──────────────────────────────────
  Widget _infos() {
    final e = _etu;
    final s = _sit;
    Widget l(String t, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 170, child: Text(t, style: const TextStyle(fontSize: 13, color: finGris))),
            Expanded(child: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
          ]),
        );
    return FkPanneau(
      titre: 'Informations',
      icone: Icons.info_outline_rounded,
      child: Column(children: [
        l('Nom complet', '${e['prenoms'] ?? ''} ${e['nom'] ?? ''}'),
        l('Matricule', '${e['matricule'] ?? ''}'),
        l('Filière', '${e['filiere_nom'] ?? ''}'),
        l('Niveau', '${e['niveau'] ?? ''}'),
        l('Téléphone du parent', '${e['tel_parent'] ?? ''}'),
        l('Année académique', widget.annee ?? ''),
        l('Situation', libelleStatut('${s['statut']}')),
      ]),
    );
  }
}

// ═══ Relance (notification, SMS, WhatsApp, page étudiant/parent) ═══
Future<void> ouvrirRelance(BuildContext context, {List<dynamic>? ids, required int nb, String? annee}) async {
  bool notif = true;
  bool sms = true;
  bool wa = false;
  final msg = TextEditingController();
  bool envoi = false;
  List<Map<String, dynamic>> liens = [];
  String? bilan;

  await finFeuille<void>(context, titre: 'Relancer $nb étudiant(s)', contenu: (c) {
    return StatefulBuilder(builder: (c, setS) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text(
          "Le rappel apparaît aussi sur la page « Ma scolarité » de l'étudiant et de son parent.",
          style: TextStyle(fontSize: 12.5, color: finGris),
        ),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: notif, onChanged: (v) => setS(() => notif = v ?? false), title: const Text("Notification dans l'application (étudiant et parent)")),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: sms, onChanged: (v) => setS(() => sms = v ?? false), title: const Text('SMS au parent')),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: wa, onChanged: (v) => setS(() => wa = v ?? false), title: const Text('WhatsApp (tu valides l\'envoi, un message à la fois)')),
        const SizedBox(height: 6),
        TextField(
          controller: msg,
          maxLines: 3,
          decoration: finChamp('Message (facultatif)', aide: 'Vide : un message automatique avec le montant restant est envoyé.'),
        ),
        const SizedBox(height: 12),
        if (bilan != null) Text(bilan!, style: const TextStyle(fontWeight: FontWeight.w700, color: finVert)),
        for (final l in liens)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.chat_rounded, color: finVert),
            title: Text('${l['nom']}'),
            trailing: TextButton(
              onPressed: () => launchUrl(Uri.parse('${l['url']}'), mode: LaunchMode.externalApplication),
              child: const Text('Ouvrir WhatsApp'),
            ),
          ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: finBleu, padding: const EdgeInsets.symmetric(vertical: 14)),
            icon: const Icon(Icons.send_rounded),
            label: Text(envoi ? 'Envoi…' : 'Envoyer la relance'),
            onPressed: envoi
                ? null
                : () async {
                    final canaux = [if (notif) 'notification', if (sms) 'sms', if (wa) 'whatsapp'];
                    if (canaux.isEmpty) {
                      finMessage(c, 'Choisis au moins un canal.', erreur: true);
                      return;
                    }
                    setS(() => envoi = true);
                    final r = await FinanceService.relancer(ids: ids, canaux: canaux, message: msg.text, annee: annee);
                    if (!c.mounted) return;
                    setS(() {
                      envoi = false;
                      if (r['success'] == true) {
                        bilan = '${r['cibles']} relancé(s) · ${r['notifications']} notification(s) · ${r['sms']} SMS';
                        liens = ((r['whatsapp'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
                      } else {
                        finMessage(c, '${r['message']}', erreur: true);
                      }
                    });
                  },
          ),
        ),
      ]);
    });
  });
}

// ═══ Fiche d'un étudiant ═══════════════════════════════════════
class FicheFinanceEtudiant extends StatefulWidget {
  final dynamic etudiantId;
  final String? annee;
  const FicheFinanceEtudiant({super.key, required this.etudiantId, required this.annee});
  @override
  State<FicheFinanceEtudiant> createState() => _FicheFinanceEtudiantState();
}

class _FicheFinanceEtudiantState extends State<FicheFinanceEtudiant> {
  Map<String, dynamic>? _d;
  bool _charge = true;
  bool _modifie = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  Future<void> _recharger() async {
    final r = await FinanceService.detailEtudiant(widget.etudiantId, widget.annee);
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

  Map<String, dynamic> get _etu => Map<String, dynamic>.from(_d!['etudiant'] as Map);
  Map<String, dynamic> get _sit => Map<String, dynamic>.from(_d!['situation'] as Map);
  List<Map<String, dynamic>> _liste(String k) => ((_d![k] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _encaisser() async {
    final id = await finFeuille<dynamic>(context, titre: 'Encaisser un paiement', contenu: (c) => FinFormEncaisser(etudiantId: widget.etudiantId, reste: finNum(_sit['reste']), annee: widget.annee));
    if (id == null) return;
    _modifie = true;
    await _recharger();
    if (!mounted) return;
    final voir = await finConfirmer(context, 'Paiement enregistré', 'Veux-tu afficher le reçu ?', oui: 'Voir le reçu');
    if (voir && mounted) await ouvrirRecu(context, id);
  }

  Future<void> _remise() async {
    final montant = TextEditingController();
    final motif = TextEditingController();
    final ok = await finFeuille<bool>(context, titre: 'Accorder une remise ou une bourse', contenu: (c) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('La remise réduit le total que cet étudiant doit payer.', style: TextStyle(fontSize: 12.5, color: finGris)),
        const SizedBox(height: 10),
        TextField(controller: montant, keyboardType: TextInputType.number, decoration: finChamp('Montant de la remise', suffixe: 'FCFA')),
        const SizedBox(height: 10),
        TextField(controller: motif, decoration: finChamp('Motif (bourse, fratrie, geste commercial…)')),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: finBleu, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: () async {
              final m = int.tryParse(montant.text.replaceAll(' ', '')) ?? 0;
              if (m <= 0) {
                finMessage(c, 'Saisis un montant.', erreur: true);
                return;
              }
              final r = await FinanceService.ajouterRemise(widget.etudiantId, m, motif.text.trim(), annee: widget.annee);
              if (!c.mounted) return;
              if (r['success'] == true) {
                Navigator.pop(c, true);
              } else {
                finMessage(c, '${r['message']}', erreur: true);
              }
            },
            child: const Text('Enregistrer la remise'),
          ),
        ),
      ]);
    });
    if (ok == true) {
      _modifie = true;
      _recharger();
    }
  }

  Future<void> _basculerBlocage() async {
    final bloque = _sit['bloque'] == true;
    if (!bloque) {
      final oui = await finConfirmer(context, "Bloquer l'accès aux notes ?", "${_etu['prenoms']} ${_etu['nom']} et ses parents ne verront plus les notes ni le bulletin.", oui: 'Bloquer', danger: true);
      if (!oui) return;
    }
    final r = await FinanceService.blocage([widget.etudiantId], !bloque, motif: 'Scolarité à régulariser');
    if (!mounted) return;
    if (r['success'] == true) {
      _modifie = true;
      finMessage(context, bloque ? 'Accès rétabli.' : 'Accès aux notes bloqué.');
      _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _annuler(Map<String, dynamic> v) async {
    final motif = TextEditingController();
    final oui = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Annuler ce versement ?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${fcfa(v['montant'])} · ${dateFr(v['created_at'])}'),
          const SizedBox(height: 10),
          TextField(controller: motif, decoration: finChamp("Motif de l'annulation (obligatoire)")),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Retour')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: finRouge), onPressed: () => Navigator.pop(c, true), child: const Text('Annuler le versement')),
        ],
      ),
    );
    final texte = motif.text.trim();
    if (oui != true) return;
    if (texte.isEmpty) {
      if (mounted) finMessage(context, "Le motif est obligatoire.", erreur: true);
      return;
    }
    final r = await FinanceService.annulerVersement(v['id'], texte);
    if (!mounted) return;
    if (r['success'] == true) {
      _modifie = true;
      _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _supprimerRemise(Map<String, dynamic> r0) async {
    final oui = await finConfirmer(context, 'Retirer cette remise ?', '${fcfa(r0['montant'])} sera de nouveau à payer.', oui: 'Retirer', danger: true);
    if (!oui) return;
    final r = await FinanceService.supprimerRemise(r0['id']);
    if (!mounted) return;
    if (r['success'] == true) {
      _modifie = true;
      _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _modifie);
      },
      child: Scaffold(
        backgroundColor: finFond,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: finTexte,
          elevation: 0,
          title: Text(_d == null ? 'Scolarité' : '${_etu['prenoms']} ${_etu['nom']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ),
        body: _charge
            ? const Center(child: CircularProgressIndicator())
            : _d == null
                ? Center(child: Text(_erreur ?? 'Erreur', style: const TextStyle(color: finRouge)))
                : _corps(),
      ),
    );
  }

  Widget _corps() {
    final s = _sit;
    final etu = _etu;
    final lignes = ((s['lignes'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final versements = _liste('versements');
    final remises = _liste('remises');
    final relances = _liste('relances');
    final bloque = s['bloque'] == true;

    return RefreshIndicator(
      onRefresh: _recharger,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        FinCarte(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text('${etu['matricule'] ?? ''} · ${etu['filiere_nom'] ?? ''} ${etu['niveau'] ?? ''}', style: const TextStyle(color: finGris, fontSize: 13)),
              ),
              FinPastille('${s['statut']}'),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              _chiffre('À payer', fcfa(s['net_a_payer']), finTexte),
              _chiffre('Payé', fcfa(s['paye']), finVert),
              _chiffre('Reste', fcfa(s['reste']), finNum(s['reste']) > 0 ? finOrange : finVert),
            ]),
            if (finNum(s['remises']) > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text('dont remises : ${fcfa(s['remises'])}', style: const TextStyle(fontSize: 12, color: finGris))),
            if (finNum(s['montant_en_retard']) > 0)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('En retard : ${fcfa(s['montant_en_retard'])}', style: const TextStyle(fontWeight: FontWeight.w700, color: finRouge))),
            if (finNum(s['excedent']) > 0)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('Trop-perçu : ${fcfa(s['excedent'])}', style: const TextStyle(fontWeight: FontWeight.w700, color: finOrange))),
          ]),
        ),
        const SizedBox(height: 10),
        if (bloque)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: finRouge.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(Icons.lock_rounded, color: finRouge),
              const SizedBox(width: 10),
              Expanded(child: Text("Accès aux notes et au bulletin bloqué${(s['motif_blocage'] ?? '').toString().isEmpty ? '' : ' : ${s['motif_blocage']}'}", style: const TextStyle(color: finRouge, fontWeight: FontWeight.w600))),
            ]),
          ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (FinDroits.peut('encaisser')) FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: finBleu), onPressed: _encaisser, icon: const Icon(Icons.add_card_rounded, size: 18), label: const Text('Encaisser')),
          if (FinDroits.peut('remises')) OutlinedButton.icon(onPressed: _remise, icon: const Icon(Icons.percent_rounded, size: 18), label: const Text('Remise')),
          if (FinDroits.peut('relances')) OutlinedButton.icon(
            onPressed: finNum(s['reste']) > 0
                ? () async {
                    await ouvrirRelance(context, ids: [widget.etudiantId], nb: 1, annee: widget.annee);
                    _modifie = true;
                    _recharger();
                  }
                : null,
            icon: const Icon(Icons.notifications_active_rounded, size: 18),
            label: const Text('Relancer'),
          ),
          if (FinDroits.peut('blocage')) OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: bloque ? finVert : finRouge),
            onPressed: _basculerBlocage,
            icon: Icon(bloque ? Icons.lock_open_rounded : Icons.lock_rounded, size: 18),
            label: Text(bloque ? "Rétablir l'accès" : 'Bloquer les notes'),
          ),
        ]),
        const SizedBox(height: 16),
        const Text('Échéancier', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        if (lignes.isEmpty) const Text('Aucun frais ne correspond à cet étudiant dans la grille.', style: TextStyle(color: finGris)),
        for (final l in lignes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FinCarte(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${l['libelle']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                  Text(fcfa(l['montant_total']), style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 6),
                for (final t in ((l['tranches'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(
                        child: Text('${t['libelle'] ?? 'Tranche ${t['numero']}'}${t['echeance'] == null ? '' : ' · avant le ${dateFr(t['echeance'])}'}', style: const TextStyle(fontSize: 13)),
                      ),
                      Text(fcfa(t['montant'], unite: false), style: const TextStyle(fontSize: 13)),
                      const SizedBox(width: 8),
                      FinPastille('${t['statut']}'),
                    ]),
                  ),
              ]),
            ),
          ),
        const SizedBox(height: 10),
        const Text('Versements', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        if (versements.isEmpty) const Text('Aucun versement.', style: TextStyle(color: finGris)),
        for (final v in versements)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FinCarte(
              child: Row(children: [
                Icon(v['statut'] == 'reussi' ? Icons.check_circle_rounded : (v['statut'] == 'annule' ? Icons.cancel_rounded : Icons.schedule_rounded),
                    color: v['statut'] == 'reussi' ? finVert : (v['statut'] == 'annule' ? finRouge : finOrange)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(fcfa(v['montant']), style: TextStyle(fontWeight: FontWeight.w800, decoration: v['statut'] == 'annule' ? TextDecoration.lineThrough : null)),
                    Text('${v['mode_label'] ?? v['mode']} · ${dateFr(v['created_at'])}${v['numero_recu'] == null ? '' : ' · ${v['numero_recu']}'}', style: const TextStyle(fontSize: 12, color: finGris)),
                    if (v['statut'] == 'annule') Text('Annulé : ${v['motif_annulation'] ?? ''}', style: const TextStyle(fontSize: 12, color: finRouge)),
                    if (v['statut'] == 'en_attente') const Text('En attente de confirmation', style: TextStyle(fontSize: 12, color: finOrange)),
                  ]),
                ),
                if (v['statut'] == 'reussi') ...[
                  IconButton(tooltip: 'Reçu', icon: const Icon(Icons.receipt_long_rounded, color: finBleu), onPressed: () => ouvrirRecu(context, v['id'])),
                  if (FinDroits.peut('annuler')) IconButton(tooltip: 'Annuler', icon: const Icon(Icons.undo_rounded, color: finRouge, size: 20), onPressed: () => _annuler(v)),
                ],
              ]),
            ),
          ),
        if (remises.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('Remises et bourses', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          for (final r in remises)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FinCarte(
                child: Row(children: [
                  const Icon(Icons.percent_rounded, color: finBleu),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${fcfa(r['montant'])}${(r['motif'] ?? '').toString().isEmpty ? '' : ' · ${r['motif']}'}')),
                  if (FinDroits.peut('remises')) IconButton(icon: const Icon(Icons.delete_outline_rounded, color: finRouge, size: 20), onPressed: () => _supprimerRemise(r)),
                ]),
              ),
            ),
        ],
        if (relances.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('Dernières relances', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          for (final r in relances)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('${dateFr(r['created_at'])} · ${((r['canaux'] as List?) ?? const []).join(', ')}', style: const TextStyle(fontSize: 12.5, color: finGris)),
            ),
        ],
        const SizedBox(height: 30),
      ]),
    );
  }

  Widget _chiffre(String t, String v, Color c) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: const TextStyle(fontSize: 12, color: finGris)),
          const SizedBox(height: 2),
          Text(v, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: c)),
        ]),
      );
}

// ═══ Formulaire d'encaissement ═════════════════════════════════
/// Formulaire d'encaissement (utilisé par la fiche étudiant et par l'onglet Caisse).
class FinFormEncaisser extends StatefulWidget {
  final dynamic etudiantId;
  final num reste;
  final String? annee;
  /// Si renseigné (ex. 'orange_money'), le moyen de paiement est imposé : pas de choix affiché.
  final String? modeFixe;
  const FinFormEncaisser({super.key, required this.etudiantId, required this.reste, this.annee, this.modeFixe});
  @override
  State<FinFormEncaisser> createState() => FinFormEncaisserState();
}

class FinFormEncaisserState extends State<FinFormEncaisser> {
  late final TextEditingController _montant = TextEditingController(text: widget.reste > 0 ? '${widget.reste.round()}' : '');
  final TextEditingController _ref = TextEditingController();
  final TextEditingController _note = TextEditingController();
  late String _mode = widget.modeFixe ?? 'especes';
  bool _envoi = false;

  @override
  void dispose() {
    _montant.dispose();
    _ref.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    final m = int.tryParse(_montant.text.replaceAll(' ', '')) ?? 0;
    if (m <= 0) {
      finMessage(context, 'Saisis un montant.', erreur: true);
      return;
    }
    if ((_mode == 'virement' || _mode == 'cheque') && _ref.text.trim().isEmpty) {
      finMessage(context, _mode == 'cheque' ? 'Saisis le numéro du chèque.' : 'Saisis la référence du virement.', erreur: true);
      return;
    }
    setState(() => _envoi = true);
    Map<String, dynamic> corps({bool exces = false}) => {
          'etudiant_id': widget.etudiantId,
          'montant': m,
          'mode': _mode,
          'reference': _ref.text.trim(),
          'note': _note.text.trim(),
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
    if (r['success'] == true) {
      Navigator.pop(context, r['versement_id']);
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.reste > 0) Text('Reste à payer : ${fcfa(widget.reste)}', style: const TextStyle(color: finGris, fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      TextField(controller: _montant, keyboardType: TextInputType.number, decoration: finChamp('Montant reçu', suffixe: 'FCFA')),
      const SizedBox(height: 10),
      if (widget.modeFixe == null)
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in kModes.entries) ChoiceChip(label: Text(e.value), selected: _mode == e.key, onSelected: (_) => setState(() => _mode = e.key)),
        ])
      else
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFE9F1FF), borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            SizedBox(
              height: 28,
              width: 40,
              child: Image.asset('assets/images/paiement/${widget.modeFixe}.png', fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.payments_rounded, color: fkBleuVif)),
            ),
            const SizedBox(width: 8),
            Text('Paiement par ${kModes[widget.modeFixe] ?? widget.modeFixe}', style: const TextStyle(fontWeight: FontWeight.w700, color: fkMarine)),
          ]),
        ),
      const SizedBox(height: 10),
      TextField(controller: _ref, decoration: finChamp(_mode == 'cheque' ? 'N° du chèque (obligatoire)' : _mode == 'virement' ? 'Référence du virement (obligatoire)' : (_mode == 'orange_money' || _mode == 'moov_money') ? 'N° de transaction (facultatif)' : 'Référence (facultatif)')),
      const SizedBox(height: 10),
      TextField(controller: _note, decoration: finChamp('Note (facultatif)')),
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: finBleu, padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: _envoi ? null : _valider,
          child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer le paiement'),
        ),
      ),
    ]);
  }
}
