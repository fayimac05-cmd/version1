// lib/admin/finance_parametres_page.dart
// Paramètres financiers (d'après la maquette) : Général + 6 onglets.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';

class FinanceParametresPage extends StatefulWidget {
  final String? annee;
  const FinanceParametresPage({super.key, required this.annee});
  @override
  State<FinanceParametresPage> createState() => _FinanceParametresPageState();
}

class _FinanceParametresPageState extends State<FinanceParametresPage> {
  Map<String, dynamic> _p = {};
  String _original = '';
  bool _charge = true;
  bool _enregistre = false;
  String? _erreur;
  int _onglet = 0;
  bool _edRegles = false;
  bool _edBlocage = false;
  final _message = TextEditingController();

  static const _onglets = [
    (Icons.settings_rounded, 'Général'),
    (Icons.credit_card_rounded, 'Moyens de paiement'),
    (Icons.list_alt_rounded, 'Règles de paiement'),
    (Icons.notifications_rounded, 'Notifications'),
    (Icons.lock_rounded, 'Blocage des notes'),
    (Icons.calculate_rounded, 'Comptabilité'),
  ];

  bool get _peut => FinDroits.peut('grille');
  bool get _modifie => jsonEncode(_p) != _original;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _recharger() async {
    final r = await FinanceService.parametres();
    if (!mounted) return;
    if (r['success'] != true) {
      setState(() {
        _charge = false;
        _erreur = '${r['message']}';
      });
      return;
    }
    _appliquer(Map<String, dynamic>.from(r['parametres'] as Map));
    setState(() {
      _charge = false;
      _erreur = null;
    });
  }

  void _appliquer(Map<String, dynamic> p) {
    _p = jsonDecode(jsonEncode(p)) as Map<String, dynamic>;
    _original = jsonEncode(_p);
    _message.text = '${_p['blocage']['message']}';
    FinParams.memoriser(_p);
  }

  List<Map<String, dynamic>> get _moyens => (_p['moyens'] as List).map((e) => e as Map<String, dynamic>).toList();
  Map<String, dynamic> get _notif => _p['notifications'] as Map<String, dynamic>;
  Map<String, dynamic> get _bloc => _p['blocage'] as Map<String, dynamic>;
  Map<String, dynamic> get _compta => _p['compta'] as Map<String, dynamic>;

  String _labelMode(String cle) {
    for (final m in _moyens) {
      if (m['cle'] == cle) return '${m['label']}';
    }
    return kModes[cle] ?? cle;
  }

  Future<void> _enregistrer() async {
    if (!_peut) {
      finMessage(context, 'Seul le Responsable Finance peut modifier les paramètres.', erreur: true);
      return;
    }
    _bloc['message'] = _message.text.trim();
    setState(() => _enregistre = true);
    final r = await FinanceService.enregistrerParametres(_p);
    if (!mounted) return;
    setState(() => _enregistre = false);
    if (r['success'] == true) {
      setState(() {
        _appliquer(Map<String, dynamic>.from(r['parametres'] as Map));
        _edRegles = false;
        _edBlocage = false;
      });
      finMessage(context, 'Paramètres enregistrés.');
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _reinitialiser() async {
    final oui = await finConfirmer(context, 'Réinitialiser ?', 'Tous les paramètres financiers reviennent aux valeurs par défaut.', oui: 'Réinitialiser', danger: true);
    if (oui != true) return;
    final r = await FinanceService.reinitialiserParametres();
    if (!mounted) return;
    if (r['success'] == true) {
      setState(() => _appliquer(Map<String, dynamic>.from(r['parametres'] as Map)));
      finMessage(context, 'Paramètres réinitialisés.');
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _exporter() async {
    await Clipboard.setData(ClipboardData(text: const JsonEncoder.withIndent('  ').convert(_p)));
    if (mounted) finMessage(context, 'Configuration copiée dans le presse-papiers.');
  }

  Future<void> _historique() async {
    final r = await FinanceService.historiqueParametres();
    if (!mounted) return;
    final l = ((r['data'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    String jh(dynamic iso) {
      final d = DateTime.tryParse('$iso')?.toLocal();
      if (d == null) return '';
      String d2(int n) => n.toString().padLeft(2, '0');
      return '${d2(d.day)}/${d2(d.month)}/${d.year} ${d2(d.hour)}:${d2(d.minute)}';
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Historique des modifications'),
        content: SizedBox(
          width: 460,
          child: l.isEmpty
              ? const Text('Aucune modification enregistrée pour le moment.')
              : ListView(shrinkWrap: true, children: [
                  for (final h in l)
                    ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.history_rounded, color: fkBleuVif), title: Text('${h['resume']}'), subtitle: Text('${jh(h['created_at'])} · ${h['par'] ?? ''}')),
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))],
      ),
    );
  }

  Future<void> _appliquerBlocage() async {
    final j = _bloc['delai_jours'];
    final oui = await finConfirmer(context, 'Appliquer le blocage maintenant ?', "Les étudiants en retard depuis plus de $j jour(s) seront bloqués pour les notes. Le message d'alerte enregistré leur sera affiché.", oui: 'Appliquer', danger: true);
    if (oui != true) return;
    final r = await FinanceService.appliquerBlocageAuto();
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, '${r['bloques']} étudiant(s) bloqué(s).');
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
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
        return ListView(padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
          FkEntete(
            icone: Icons.settings_rounded,
            titre: 'Paramètres financiers',
            sousTitre: "Configurez les règles, moyens de paiement et options financières de l'établissement.",
            libelleBouton: _enregistre ? 'Enregistrement…' : 'Enregistrer',
            iconeBouton: Icons.save_rounded,
            onBouton: _enregistre ? null : _enregistrer,
          ),
          const SizedBox(height: 10),
          const FkInfo("Ces paramètres s'appliquent à toutes les opérations financières de l'établissement."),
          if (!_peut) ...[const SizedBox(height: 8), const FkInfo('Lecture seule : seul le Responsable Finance peut modifier ces paramètres.')],
          if (_modifie && _peut) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFFFFF3D6), borderRadius: BorderRadius.circular(8)),
              child: const Row(children: [Icon(Icons.edit_note_rounded, color: finOrange), SizedBox(width: 8), Expanded(child: Text("Modifications non enregistrées : clique sur « Enregistrer ».", style: TextStyle(fontWeight: FontWeight.w700)))]),
            ),
          ],
          const SizedBox(height: 14),
          _barreOnglets(),
          const SizedBox(height: 14),
          if (_onglet == 0) ..._general(large) else _panneauDe(_onglet),
        ]);
      }),
    );
  }

  Widget _barreOnglets() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (var i = 0; i < _onglets.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _onglet = i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: BoxDecoration(
                  color: _onglet == i ? fkBleuVif : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _onglet == i ? fkBleuVif : fkBordure),
                ),
                child: Row(children: [
                  Icon(_onglets[i].$1, size: 18, color: _onglet == i ? Colors.white : fkMarine),
                  const SizedBox(width: 8),
                  Text(_onglets[i].$2, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: _onglet == i ? Colors.white : fkMarine)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _panneauDe(int i) {
    switch (i) {
      case 1:
        return _panMoyens();
      case 2:
        return _panRegles();
      case 3:
        return _panNotifs();
      case 4:
        return _panBlocage();
      default:
        return _panCompta();
    }
  }

  List<Widget> _general(bool large) {
    final haut = large
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: _panMoyens()), const SizedBox(width: 16), Expanded(child: _panRegles())])
        : Column(children: [_panMoyens(), const SizedBox(height: 14), _panRegles()]);
    final milieu = large
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: _panNotifs()), const SizedBox(width: 16), Expanded(child: _panBlocage())])
        : Column(children: [_panNotifs(), const SizedBox(height: 14), _panBlocage()]);
    final bas = large
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: _panCompta()), const SizedBox(width: 16), Expanded(child: _panActions())])
        : Column(children: [_panCompta(), const SizedBox(height: 14), _panActions()]);
    return [haut, const SizedBox(height: 16), milieu, const SizedBox(height: 16), bas];
  }

  Widget _blanc(String texte, VoidCallback? onTap, {IconData? icone}) => OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icone ?? Icons.edit_rounded, size: 16, color: Colors.white),
        label: Text(texte, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white70), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
      );

  // ── Moyens de paiement ──────────────────────────────────────
  Widget _panMoyens() {
    final l = _moyens;
    return FkPanneau(
      titre: 'Moyens de paiement',
      icone: Icons.credit_card_rounded,
      padding: EdgeInsets.zero,
      action: _peut ? _blanc('Ajouter', _ajouterMoyen, icone: Icons.add_circle_outline_rounded) : null,
      child: FkTableau(
        colonnes: const ['#', 'Moyen de paiement', 'Statut', 'Actions'],
        poids: const [1, 6, 3, 3],
        largeurMin: 380,
        lignes: [
          for (var i = 0; i < l.length; i++)
            [
              fkCell('${i + 1}'),
              fkCell('${l[i]['label']}', gras: true),
              l[i]['actif'] == true ? FkEtiquette.vert('Actif') : FkEtiquette.gris('Inactif'),
              Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Modifier', visualDensity: VisualDensity.compact, icon: const Icon(Icons.edit_note_rounded, color: fkBleuVif), onPressed: _peut ? () => _modifierMoyen(l[i]) : null),
                IconButton(
                  tooltip: l[i]['actif'] == true ? 'Désactiver' : 'Réactiver',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(l[i]['actif'] == true ? Icons.delete_outline_rounded : Icons.restore_rounded, color: l[i]['actif'] == true ? finRouge : finVert),
                  onPressed: _peut ? () => _basculer(l[i]) : null,
                ),
              ]),
            ],
        ],
      ),
    );
  }

  void _basculer(Map<String, dynamic> m) {
    final actifs = _moyens.where((x) => x['actif'] == true).length;
    if (m['actif'] == true && actifs <= 1) {
      finMessage(context, 'Au moins un moyen de paiement doit rester actif.', erreur: true);
      return;
    }
    setState(() => m['actif'] = !(m['actif'] == true));
  }

  Future<void> _modifierMoyen(Map<String, dynamic> m) async {
    final c = TextEditingController(text: '${m['label']}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modifier le moyen de paiement'),
        content: SizedBox(width: 360, child: FkChamp(libelle: 'Nom affiché', controller: c)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Valider')),
        ],
      ),
    );
    if (ok == true && c.text.trim().isNotEmpty) setState(() => m['label'] = c.text.trim());
  }

  Future<void> _ajouterMoyen() async {
    final inactifs = _moyens.where((m) => m['actif'] != true).toList();
    if (inactifs.isEmpty) {
      finMessage(context, 'Tous les moyens de paiement disponibles sont déjà actifs.');
      return;
    }
    final choix = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Réactiver un moyen de paiement'),
        children: [for (final m in inactifs) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, m), child: Text('${m['label']}', style: const TextStyle(fontSize: 15)))],
      ),
    );
    if (choix != null) setState(() => choix['actif'] = true);
  }

  // ── Règles de paiement par tranche ──────────────────────────
  Widget _panRegles() {
    final t = (_p['tranches'] as List).map((e) => e as Map<String, dynamic>).toList();
    return FkPanneau(
      titre: 'Règles de paiement par tranche',
      icone: Icons.list_alt_rounded,
      action: _peut ? _blanc(_edRegles ? 'Terminer' : 'Modifier', () => setState(() => _edRegles = !_edRegles), icone: _edRegles ? Icons.check_rounded : Icons.edit_rounded) : null,
      child: Column(children: [
        for (var i = 0; i < t.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: LayoutBuilder(builder: (context, b) {
              final champ = _edRegles
                  ? TextFormField(initialValue: '${t[i]['seuil']}', onChanged: (v) => t[i]['seuil'] = v, decoration: fkDeco())
                  : _lecture('${t[i]['seuil']}');
              final modes = ((t[i]['modes'] as List?) ?? const []).map((e) => _labelMode('$e')).join(' / ');
              final selecteur = InkWell(
                onTap: _edRegles ? () => _choisirModes(t[i]) : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                  decoration: BoxDecoration(color: _edRegles ? Colors.white : const Color(0xFFF4F7FC), borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
                  child: Row(children: [Expanded(child: Text(modes.isEmpty ? 'Aucun' : modes, style: const TextStyle(fontSize: 13.5), overflow: TextOverflow.ellipsis)), if (_edRegles) const Icon(Icons.keyboard_arrow_down_rounded)]),
                ),
              );
              if (b.maxWidth < 460) {
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Tranche ${i + 1} :', style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  champ,
                  const SizedBox(height: 6),
                  selecteur,
                ]);
              }
              return Row(children: [
                SizedBox(width: 85, child: Text('Tranche ${i + 1} :', style: const TextStyle(fontWeight: FontWeight.w800))),
                Expanded(flex: 4, child: champ),
                const SizedBox(width: 10),
                const Text('Mode :', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Expanded(flex: 5, child: selecteur),
              ]);
            }),
          ),
        const FkInfo('Les paiements doivent être effectués par tranche selon le montant des frais. (Règle indicative : elle guide le caissier, elle ne bloque pas un paiement.)'),
      ]),
    );
  }

  Widget _lecture(String texte) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(color: const Color(0xFFF4F7FC), borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
        child: Text(texte, style: const TextStyle(fontSize: 13.5)),
      );

  Future<void> _choisirModes(Map<String, dynamic> tranche) async {
    final sel = <String>{for (final e in (tranche['modes'] as List? ?? const [])) '$e'};
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, maj) => AlertDialog(
          title: const Text('Moyens autorisés pour cette tranche'),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final m in _moyens)
                CheckboxListTile(
                  dense: true,
                  value: sel.contains(m['cle']),
                  title: Text('${m['label']}'),
                  onChanged: (v) => maj(() => v == true ? sel.add('${m['cle']}') : sel.remove('${m['cle']}')),
                ),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Valider'))],
        ),
      ),
    );
    setState(() => tranche['modes'] = sel.toList());
  }

  // ── Notifications ───────────────────────────────────────────
  static const _canaux = {'notification': 'Notification app', 'sms': 'SMS', 'whatsapp': 'WhatsApp', 'sms_notification': 'SMS et notification'};

  Widget _ligneNotif(String libelle, bool actif, ValueChanged<bool> onActif, Widget droite) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(builder: (context, b) {
        final sw = Switch(value: actif, onChanged: _peut ? onActif : null, activeColor: fkBleuVif);
        if (b.maxWidth < 440) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [sw, const SizedBox(width: 8), Expanded(child: Text(libelle, style: const TextStyle(fontWeight: FontWeight.w700)))]), droite]);
        }
        return Row(children: [sw, const SizedBox(width: 10), Expanded(flex: 5, child: Text(libelle, style: const TextStyle(fontWeight: FontWeight.w700))), const SizedBox(width: 10), Expanded(flex: 4, child: droite)]);
      }),
    );
  }

  Widget _panNotifs() {
    final pi = _notif['parents_impaye'] as Map<String, dynamic>;
    final rb = _notif['rappel_blocage'] as Map<String, dynamic>;
    final pr = _notif['paiement_reussi'] as Map<String, dynamic>;
    return FkPanneau(
      titre: 'Options de notifications',
      icone: Icons.notifications_rounded,
      action: _onglet == 0 ? _blanc('Configurer', () => setState(() => _onglet = 3), icone: Icons.settings_rounded) : null,
      child: Column(children: [
        _ligneNotif("Notifier les parents en cas d'impayé", pi['actif'] == true, (v) => setState(() => pi['actif'] = v),
            FkSelect<String>(libelle: '', valeur: '${pi['canal']}', options: _canaux.keys.toList(), texte: (v) => _canaux[v] ?? v, onChange: (v) => setState(() => pi['canal'] = v))),
        _ligneNotif('Envoyer un rappel avant blocage des notes', rb['actif'] == true, (v) => setState(() => rb['actif'] = v),
            FkSelect<int>(libelle: '', valeur: (rb['jours'] as num).toInt(), options: const [1, 2, 3, 5, 7, 10], texte: (v) => '$v jour${v > 1 ? 's' : ''} avant', onChange: (v) => setState(() => rb['jours'] = v))),
        _ligneNotif('Avertir après paiement réussi', pr['actif'] == true, (v) => setState(() => pr['actif'] = v),
            FkSelect<String>(libelle: '', valeur: '${pr['canal']}', options: _canaux.keys.toList(), texte: (v) => _canaux[v] ?? v, onChange: (v) => setState(() => pr['canal'] = v))),
        const FkInfo("« Avertir après paiement réussi » agit toujours. « Notifier les parents en cas d'impayé » (relance hebdomadaire) et « Rappel avant blocage » agissent chaque matin quand le blocage automatique est activé (onglet Règles de blocage). Les relances manuelles se lancent depuis « Impayés & relances »."),
      ]),
    );
  }

  // ── Blocage des notes ───────────────────────────────────────
  Widget _panBlocage() {
    final delai = (_bloc['delai_jours'] as num).toInt();
    final opt = {0, 3, 7, 15, 30, delai}.toList()..sort();
    return FkPanneau(
      titre: 'Règles de blocage des notes',
      icone: Icons.lock_rounded,
      action: _peut ? _blanc(_edBlocage ? 'Terminer' : 'Modifier', () => setState(() => _edBlocage = !_edBlocage), icone: _edBlocage ? Icons.check_rounded : Icons.edit_rounded) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const FkLibelle('Délai de tolérance'),
        const SizedBox(height: 4),
        IgnorePointer(
          ignoring: !_edBlocage,
          child: Opacity(
            opacity: _edBlocage ? 1 : 0.75,
            child: FkSelect<int>(libelle: '', valeur: delai, options: opt, texte: (v) => v == 0 ? "Dès l'échéance" : '$v jours après l\'échéance', onChange: (v) => setState(() => _bloc['delai_jours'] = v)),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Switch(value: _bloc['auto'] == true, onChanged: _edBlocage ? (v) => setState(() => _bloc['auto'] = v) : null, activeColor: fkBleuVif),
          const SizedBox(width: 8),
          Text(_bloc['auto'] == true ? 'Blocage automatique : Activé' : 'Blocage automatique : Désactivé', style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        const FkLibelle("Message d'alerte"),
        const SizedBox(height: 4),
        TextField(controller: _message, enabled: _edBlocage, minLines: 2, maxLines: 4, onChanged: (v) => _bloc['message'] = v, decoration: fkDeco(grise: !_edBlocage)),
        const SizedBox(height: 12),
        if (FinDroits.peut('blocage'))
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _modifie ? () => finMessage(context, "Enregistre d'abord les paramètres.", erreur: true) : _appliquerBlocage,
              icon: const Icon(Icons.lock_clock_rounded, size: 18),
              label: const Text('Appliquer le blocage maintenant'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
            ),
          ),
        const SizedBox(height: 10),
        const FkInfo("Le message est celui que l'étudiant voit quand ses notes sont bloquées. « Appliquer le blocage maintenant » agit tout de suite. Avec « Blocage automatique : Activé », le serveur fait le travail seul chaque matin vers 8 h : il envoie le rappel avant blocage, bloque les étudiants dont le retard dépasse le délai de tolérance, et relance une fois par semaine les impayés selon les options de notifications. Chaque passage est noté dans l'historique des paramètres."),
      ]),
    );
  }

  // ── Comptabilité ────────────────────────────────────────────
  Widget _panCompta() {
    Widget ligne(String l, Widget w) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: LayoutBuilder(builder: (context, b) {
            if (b.maxWidth < 420) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 4), w]);
            return Row(children: [SizedBox(width: 180, child: Text(l, style: const TextStyle(fontWeight: FontWeight.w800))), Expanded(child: w)]);
          }),
        );
    const arrondis = {'unite_superieure': "À l'unité supérieure", 'unite_inferieure': "À l'unité inférieure", 'plus_proche': "À l'unité la plus proche", 'aucun': 'Sans arrondi'};
    return FkPanneau(
      titre: 'Paramètres comptables',
      icone: Icons.calculate_rounded,
      child: Column(children: [
        ligne('Exercice financier courant :', _lecture(widget.annee ?? '')),
        ligne('Devise :', _lecture('FCFA (Franc CFA)')),
        ligne('Compte par défaut :', IgnorePointer(ignoring: !_peut, child: FkSelect<String>(libelle: '', valeur: '${_compta['compte_defaut']}', options: const ['Caisse Principale', 'Banque', 'Mobile Money'], texte: (v) => v, onChange: (v) => setState(() => _compta['compte_defaut'] = v)))),
        ligne("Mode d'arrondi :", IgnorePointer(ignoring: !_peut, child: FkSelect<String>(libelle: '', valeur: '${_compta['arrondi']}', options: arrondis.keys.toList(), texte: (v) => arrondis[v] ?? v, onChange: (v) => setState(() => _compta['arrondi'] = v)))),
        const FkInfo("L'exercice courant se change avec le sélecteur d'année en haut. Le compte par défaut et l'arrondi sont enregistrés pour la comptabilité (non encore appliqués aux écritures)."),
      ]),
    );
  }

  // ── Actions et sauvegarde ───────────────────────────────────
  Widget _panActions() {
    return FkPanneau(
      titre: 'Actions et sauvegarde',
      icone: Icons.check_circle_rounded,
      child: LayoutBuilder(builder: (context, b) {
        final cols = b.maxWidth >= 480 ? 4 : 2;
        final w = (b.maxWidth - 10 * (cols - 1)) / cols;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          SizedBox(width: w, child: FkTuile(icone: Icons.save_rounded, libelle: 'Enregistrer les paramètres', onTap: _enregistre ? null : _enregistrer)),
          SizedBox(width: w, child: FkTuile(icone: Icons.restart_alt_rounded, libelle: 'Réinitialiser par défaut', onTap: _peut ? _reinitialiser : null)),
          SizedBox(width: w, child: FkTuile(icone: Icons.description_rounded, libelle: 'Exporter la configuration', couleur: finVert, onTap: _exporter)),
          SizedBox(width: w, child: FkTuile(icone: Icons.history_rounded, libelle: 'Historique des modifications', couleur: const Color(0xFF6D4AFF), onTap: _historique)),
        ]);
      }),
    );
  }
}
