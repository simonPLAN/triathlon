# CLAUDE.md

## Git

- Toujours travailler sur une branche `dev/...` (ex. `dev/refonte-ecrans`), jamais directement sur `Master`.
- Si la branche courante est `Master`, créer une branche `dev/...` avant toute modification.
- Ne jamais pousser sur `Master` (ni `git push origin Master`, ni force-push, ni merge local poussé).

## Projet

- Application **Flutter** avec backend **Supabase** (dossier `supabase/`).
- Noms en **français** : classes, méthodes, variables, fichiers, tables et colonnes.

## Architecture hexagonale

Le code de `lib/` est découpé en couches :

- `domain/` : entités, objets valeur, règles métier et ports (interfaces). Aucune dépendance vers Flutter, Supabase ou les autres couches.
- `application/` : cas d'usage, qui orchestrent le domaine via les ports. Dépend uniquement de `domain/`.
- `infrastructure/` : adaptateurs qui implémentent les ports (Supabase, stockage, API externes).
- `presentation/` : écrans, widgets et gestion d'état Flutter. Appelle les cas d'usage de `application/`, jamais `infrastructure/` directement.

Les dépendances pointent toujours vers l'intérieur (presentation / infrastructure → application → domain).
