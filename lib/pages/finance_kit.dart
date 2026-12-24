// lib/pages/finance_kit.dart
// Composants visuels communs de l'espace Finance (d'après les maquettes) :
// grand titre avec icône ronde, cartes de chiffres colorées, blocs à bandeau bleu foncé,
// tableaux, étiquettes de statut, tuiles d'actions rapides, listes déroulantes.
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'finance_ui.dart';

const Color fkFond = Color(0xFFEEF3FB);
const Color fkMarine = Color(0xFF0B2C6B);
const Color fkBleuVif = Color(0xFF1263E6);
const Color fkBordure = Color(0xFFD9E3F2);

/// Grand titre de page : icône ronde bleue, titre, sous-titre et bouton d'action à droite.
class FkEntete extends StatelessWidget {
  final IconData icone;
  final String titre;
  final String sousTitre;
  final String? libelleBouton;
  final IconData iconeBouton;
  final VoidCallback? onBouton;
  const FkEntete({
    super.key,
    required this.icone,
    required this.titre,
    required this.sousTitre,
    this.libelleBouton,
    this.iconeBouton = Icons.add_rounded,
    this.onBouton,
  });

  @override
  Widget build(BuildContext context) {
    final bouton = libelleBouton == null
        ? null
        : FilledButton.icon(
            onPressed: onBouton,
            icon: Icon(iconeBouton, size: 20),
            label: Text(libelleBouton!, style: const TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(
              backgroundColor: fkBleuVif,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
    return LayoutBuilder(builder: (context, c) {
      final etroit = c.maxWidth < 700;
      final bloc = Row(children: [
        Container(
          width: etroit ? 52 : 66,
          height: etroit ? 52 : 66,
          decoration: const BoxDecoration(color: fkBleuVif, shape: BoxShape.circle),
          child: Icon(icone, color: Colors.white, size: etroit ? 26 : 32),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titre, style: TextStyle(fontSize: etroit ? 21 : 28, fontWeight: FontWeight.w800, color: fkMarine)),
            const SizedBox(height: 2),
            Text(sousTitre, style: TextStyle(fontSize: etroit ? 12.5 : 14.5, color: const Color(0xFF334155))),
          ]),
        ),
        if (!etroit && bouton != null) bouton,
      ]);
      if (etroit && bouton != null) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [bloc, const SizedBox(height: 10), bouton]);
      }
      return bloc;
    });
  }
}

/// Carte de chiffre : fond pastel, icône ronde colorée, titre, valeur, petite note.
class FkKpi extends StatelessWidget {
  final IconData icone;
  final Color couleur; // couleur de l'icône
  final Color fond; // fond pastel de la carte
  final String titre;
  final String valeur;
  final String? note;
  final double? progression; // 0..1 : petite barre sous la valeur
  const FkKpi({
    super.key,
    required this.icone,
    required this.couleur,
    required this.fond,
    required this.titre,
    required this.valeur,
    this.note,
    this.progression,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: couleur.withValues(alpha: 0.18)),
        boxShadow: [BoxShadow(color: couleur.withValues(alpha: 0.10), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Row(children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(color: couleur, shape: BoxShape.circle),
          child: Icon(icone, color: Colors.white, size: 25),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Color(0xFF1E293B), fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(valeur, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: finTexte)),
            if (progression != null) ...[
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: progression!.clamp(0.0, 1.0), minHeight: 5, backgroundColor: Colors.white, color: couleur),
              ),
            ],
            if (note != null) Text(note!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: finGris)),
          ]),
        ),
      ]),
    );
  }
}

/// Rangée de cartes de chiffres : 4 en ligne sur grand écran, 2 par ligne sur petit écran.
class FkRangeeKpi extends StatelessWidget {
  final List<Widget> cartes;
  const FkRangeeKpi({super.key, required this.cartes});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final colonnes = c.maxWidth >= 1000 ? cartes.length : (c.maxWidth >= 560 ? 2 : 1);
      const ecart = 12.0;
      final largeur = (c.maxWidth - ecart * (colonnes - 1)) / colonnes;
      return Wrap(spacing: ecart, runSpacing: ecart, children: [for (final k in cartes) SizedBox(width: largeur, child: k)]);
    });
  }
}

/// Bloc blanc avec bandeau bleu foncé (titre + icône + action facultative à droite).
class FkPanneau extends StatelessWidget {
  final String titre;
  final IconData? icone;
  final Widget? action;
  final Widget child;
  final EdgeInsetsGeometry padding;
  const FkPanneau({super.key, required this.titre, this.icone, this.action, required this.child, this.padding = const EdgeInsets.all(14)});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fkBordure),
        boxShadow: [BoxShadow(color: fkMarine.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Container(
            color: fkMarine,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              if (icone != null) ...[Icon(icone, color: Colors.white, size: 20), const SizedBox(width: 9)],
              Expanded(child: Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800))),
              if (action != null) action!,
            ]),
          ),
          Padding(padding: padding, child: child),
        ]),
      ),
    );
  }
}

/// Étiquette de statut arrondie.
class FkEtiquette extends StatelessWidget {
  final String texte;
  final Color fond;
  final Color encre;
  const FkEtiquette(this.texte, {super.key, required this.fond, required this.encre});
  factory FkEtiquette.vert(String t) => FkEtiquette(t, fond: const Color(0xFFCDEFD8), encre: const Color(0xFF166534));
  factory FkEtiquette.orange(String t) => FkEtiquette(t, fond: const Color(0xFFFFE3B0), encre: const Color(0xFF9A5B00));
  factory FkEtiquette.rouge(String t) => FkEtiquette(t, fond: const Color(0xFFFFD6D6), encre: const Color(0xFFB91C1C));
  factory FkEtiquette.bleu(String t) => FkEtiquette(t, fond: const Color(0xFFD6E6FF), encre: const Color(0xFF1D4ED8));
  factory FkEtiquette.gris(String t) => FkEtiquette(t, fond: const Color(0xFFE2E8F0), encre: const Color(0xFF475569));
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(20)),
      child: Text(texte, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: encre)),
    );
  }
}

/// Tableau simple : colonnes à largeurs relatives, défile à l'horizontale si l'écran est étroit.
class FkTableau extends StatelessWidget {
  final List<String> colonnes;
  final List<int> poids;
  final List<List<Widget>> lignes;
  final String vide;
  final double largeurMin;
  const FkTableau({super.key, required this.colonnes, required this.poids, required this.lignes, this.vide = 'Aucune donnée.', this.largeurMin = 560});

  Widget _rangee(List<Widget> cellules, {bool entete = false}) {
    return Container(
      decoration: BoxDecoration(
        color: entete ? const Color(0xFFEAF1FB) : Colors.white,
        border: const Border(bottom: BorderSide(color: Color(0xFFE5ECF6))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Row(children: [
        for (var i = 0; i < cellules.length; i++)
          Expanded(flex: poids[i], child: Padding(padding: const EdgeInsets.only(right: 6), child: Align(alignment: Alignment.centerLeft, child: cellules[i]))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final largeur = math.max(c.maxWidth, largeurMin);
      final corps = Column(mainAxisSize: MainAxisSize.min, children: [
        _rangee([for (final t in colonnes) Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: finTexte))], entete: true),
        if (lignes.isEmpty)
          Padding(padding: const EdgeInsets.all(22), child: Text(vide, style: const TextStyle(color: finGris)))
        else
          for (final l in lignes) _rangee(l),
      ]);
      if (largeur <= c.maxWidth) return corps;
      return SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: largeur, child: corps));
    });
  }
}

/// Texte de cellule standard.
Widget fkCell(String t, {bool gras = false, Color? couleur}) =>
    Text(t, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.8, fontWeight: gras ? FontWeight.w800 : FontWeight.w500, color: couleur ?? finTexte));

/// Tuile d'action rapide (icône colorée + libellé).
class FkTuile extends StatelessWidget {
  final IconData icone;
  final String libelle;
  final Color couleur;
  final VoidCallback? onTap;
  const FkTuile({super.key, required this.icone, required this.libelle, this.couleur = fkBleuVif, this.onTap});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: fkBordure)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icone, color: couleur, size: 28),
            const SizedBox(height: 6),
            Text(libelle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fkMarine)),
          ]),
        ),
      ),
    );
  }
}

/// Étiquette de champ : « Libellé * ».
class FkLibelle extends StatelessWidget {
  final String texte;
  final bool requis;
  const FkLibelle(this.texte, {super.key, this.requis = false});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Text.rich(TextSpan(children: [
        TextSpan(text: texte, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: finTexte)),
        if (requis) const TextSpan(text: ' *', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: finRouge)),
      ])),
    );
  }
}

InputDecoration fkDeco({String? indice, String? suffixe, IconData? icone, bool grise = false}) => InputDecoration(
      hintText: indice,
      suffixText: suffixe,
      suffixIcon: icone == null ? null : Icon(icone, size: 20, color: finGris),
      isDense: true,
      filled: true,
      fillColor: grise ? const Color(0xFFE9EEF6) : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: fkBordure)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: fkBordure)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: fkBleuVif, width: 1.6)),
    );

/// Champ de saisie avec son libellé au-dessus.
class FkChamp extends StatelessWidget {
  final String libelle;
  final bool requis;
  final TextEditingController? controller;
  final String? indice;
  final String? suffixe;
  final bool lectureSeule;
  final TextInputType? type;
  final int lignes;
  final ValueChanged<String>? onChanged;
  final String? valeur; // texte fixe (champ grisé, non modifiable)
  const FkChamp({super.key, required this.libelle, this.requis = false, this.controller, this.indice, this.suffixe, this.lectureSeule = false, this.type, this.lignes = 1, this.onChanged, this.valeur});
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FkLibelle(libelle, requis: requis),
      if (valeur != null)
        TextFormField(
          key: ValueKey('${libelle}_$valeur'),
          initialValue: valeur,
          readOnly: true,
          decoration: fkDeco(grise: true),
        )
      else
      TextField(
        controller: controller,
        readOnly: lectureSeule,
        keyboardType: type,
        maxLines: lignes,
        onChanged: onChanged,
        decoration: fkDeco(indice: indice, suffixe: suffixe, grise: lectureSeule),
      ),
    ]);
  }
}

/// Liste déroulante (sans DropdownButton, qui provoque des bugs sur Flutter Web).
class FkSelect<T> extends StatelessWidget {
  final String libelle;
  final bool requis;
  final T? valeur;
  final List<T> options;
  final String Function(T) texte;
  final ValueChanged<T> onChange;
  final String indice;
  final IconData? icone;
  const FkSelect({super.key, required this.libelle, this.requis = false, required this.valeur, required this.options, required this.texte, required this.onChange, this.indice = 'Choisir…', this.icone});
  @override
  Widget build(BuildContext context) {
    final v = valeur;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (libelle.isNotEmpty) FkLibelle(libelle, requis: requis),
      PopupMenuButton<T>(
        enabled: options.isNotEmpty,
        position: PopupMenuPosition.under,
        onSelected: onChange,
        itemBuilder: (_) => [for (final o in options) PopupMenuItem<T>(value: o, child: Text(texte(o)))],
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
          child: Row(children: [
            if (icone != null) ...[Icon(icone, size: 18, color: fkBleuVif), const SizedBox(width: 8)],
            Expanded(
              child: Text(v == null ? indice : texte(v),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: v == null ? finGris : finTexte, fontWeight: FontWeight.w600)),
            ),
            const Icon(Icons.keyboard_arrow_down_rounded, color: finTexte),
          ]),
        ),
      ),
    ]);
  }
}

/// Anneau de répartition avec un texte au centre.
class FkAnneau extends StatelessWidget {
  final List<double> valeurs;
  final List<Color> couleurs;
  final Widget centre;
  final double taille;
  const FkAnneau({super.key, required this.valeurs, required this.couleurs, required this.centre, this.taille = 150});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: taille,
      height: taille,
      child: CustomPaint(painter: _PeintreAnneau(valeurs, couleurs), child: Center(child: centre)),
    );
  }
}

class _PeintreAnneau extends CustomPainter {
  final List<double> valeurs;
  final List<Color> couleurs;
  _PeintreAnneau(this.valeurs, this.couleurs);
  @override
  void paint(Canvas canvas, Size size) {
    final total = valeurs.fold<double>(0, (a, b) => a + b);
    final epaisseur = size.width * 0.18;
    final rect = Rect.fromLTWH(epaisseur / 2, epaisseur / 2, size.width - epaisseur, size.height - epaisseur);
    final fond = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = epaisseur
      ..color = const Color(0xFFE5ECF6);
    canvas.drawArc(rect, 0, math.pi * 2, false, fond);
    if (total <= 0) return;
    var debut = -math.pi / 2;
    for (var i = 0; i < valeurs.length; i++) {
      final angle = valeurs[i] / total * math.pi * 2;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = epaisseur
        ..color = couleurs[i % couleurs.length];
      canvas.drawArc(rect, debut, angle, false, p);
      debut += angle;
    }
  }

  @override
  bool shouldRepaint(covariant _PeintreAnneau old) => true;
}

/// Bandeau d'information bleu clair.
class FkInfo extends StatelessWidget {
  final String texte;
  const FkInfo(this.texte, {super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFE3EEFF), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFB9D2FA))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.info_rounded, color: fkBleuVif, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Text(texte, style: const TextStyle(fontSize: 13, color: fkMarine, height: 1.4, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}
