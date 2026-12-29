# SafeCity — Backend (API + base de données)

API FastAPI qui sert l'application Flutter et reçoit les alertes des caméras intelligentes.
Les données sont stockées dans **SQLite** (local, aucun compte à créer) ou dans **Firebase Firestore**
(production) : même code, on change une variable d'environnement.

```
Application Flutter ──┐
                      ├──►  API FastAPI  ──►  SQLite (local)  ou  Firestore (Firebase)
Caméras IA (Python) ──┘     (rôles, règles, JWT, clés caméras)
```

## Démarrer (Windows, dans ce dossier)

```
python -m venv venv
venv\Scripts\activate
pip install -r requirements-dev.txt
python seed.py                                           (comptes et alertes de démonstration)
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```
Ouvrez http://localhost:8000/docs : documentation interactive de toute l'API.
`python -m pytest -q` lance les 17 tests. `python seed.py --reset` repart de zéro.

### Comptes de démonstration (mots de passe de DÉMO)

| Rôle | E-mail | Mot de passe |
|---|---|---|
| Administrateur | admin@safecity.dz | Admin123 |
| Service d'authenticité | verif@safecity.dz | Verif123 |
| Citoyen | citoyen@safecity.dz | Citoyen123 |

`seed.py` affiche aussi les **clés des caméras** (CAM-01…) et les copie dans `data/demo_camera_keys.txt`.
Le programme d'IA utilise une de ces clés. Un administrateur peut en créer d'autres dans l'application.

## Qui peut faire quoi (appliqué par le SERVEUR, pas seulement par l'application)

| Action | Citoyen | Authenticité | Administrateur | Caméra (clé) |
|---|:-:|:-:|:-:|:-:|
| S'inscrire, se connecter | ✔ | ✔ | ✔ | |
| Signaler un problème (photo, GPS) | ✔ | | | |
| Confirmer « je vois aussi ce problème » | ✔ | | | |
| Voir la carte : ses alertes + celles déjà vérifiées | ✔ | | | |
| Voir toutes les alertes (y compris à vérifier) | | ✔ | ✔ | |
| Voir les images des caméras | | ✔ | ✔ | |
| **Vérifier** : confirmer / rejeter, corriger catégorie et urgence, fusionner un doublon | | ✔ | | |
| Suspendre / réactiver un compte **citoyen** | | ✔ | ✔ | |
| **Traiter** : mobiliser un service, noter, clôturer | | | ✔ | |
| Gérer les caméras (ajout, activation, nouvelle clé) | | | ✔ | |
| Créer les comptes du personnel, changer les rôles | | | ✔ | |
| Statistiques (dont taux de faux positifs de l'IA) | | ✔ | ✔ | |
| Envoyer une détection / un signal de vie | | | | ✔ |

**Cycle de vie d'une alerte** : `nouveau (à vérifier)` → *authenticité* → `valide` → *administrateur* → `enCours` → `resolu`.
À tout moment avant la fin : `rejete` (faux positif, doublon…). Un motif est obligatoire pour un rejet.

## Sécurité mise en place

- Mots de passe hachés (scrypt), jamais stockés ni renvoyés en clair.
- Jetons JWT signés ; la clé de signature est générée au premier lancement (`data/secret.key`) ou donnée par `SAFECITY_SECRET`.
- Blocage après 5 mots de passe faux en 10 minutes.
- Chaque caméra a sa **clé secrète** (stockée uniquement sous forme d'empreinte, affichée une seule fois, renouvelable). La caméra n'envoie que le *type* de détection et sa confiance : titre, urgence, lieu viennent du serveur.
- Les images des caméras ne sont visibles que du personnel.
- Les photos envoyées sont reconnues par leur contenu (pas par leur nom) et limitées à 5 Mo.
- Une alerte non vérifiée ou rejetée renvoie « introuvable » aux autres citoyens (on ne révèle pas son existence).

## Détection IA avec la caméra du téléphone (`POST /ingest/phone`)

Tout utilisateur connecté peut lancer la « Détection IA » dans l'application : le téléphone envoie une image
toutes les ~1,5 s avec la position GPS. Le serveur (`app/detector.py`, YOLOv8-pose sur CPU) repère les personnes,
leurs postures et leurs mouvements, et détecte : **chute, personne au sol, bagarre possible, agression possible,
attroupement, mouvement de foule suspect**. Une alerte n'est créée qu'après confirmation sur 2 images (sauf chute)
et si la confiance atteint 60 % (`SAFECITY_DETECT_MIN`). Elle suit ensuite le circuit normal :
`nouveau` → **service d'authenticité** (vérifie) → `valide` → **administrateur** (mobilise un service) → `enCours` → `resolu`.

- Installation : `pip install -r requirements.txt` (installe PyTorch, plusieurs centaines de Mo). Le modèle
  `yolov8s-pose.pt` (23 Mo) est fourni dans ce dossier ; sinon il est téléchargé au premier lancement.
- `SAFECITY_POSE_MODEL=yolov8n-pose.pt` : modèle plus léger pour un serveur peu puissant (moins précis sur les personnes allongées).
- Ce sont des **suspicions** : la décision finale reste humaine. Les captures ne sont visibles que du personnel.
- Les routes des caméras fixes (`/ingest/alerts`, `/cameras`…) sont conservées mais l'application ne les utilise plus.

## Passer sur Firestore (Firebase)

1. Créez un projet sur https://console.firebase.google.com puis *Firestore Database* (mode production).
2. *Paramètres du projet > Comptes de service > Générer une clé privée* → fichier JSON (à garder secret, ne jamais le mettre sur GitHub).
3. Collez le contenu de `firestore.rules` dans *Firestore > Règles* (bloque tout accès direct : seul le backend accède à la base).
4. Lancez :
```
pip install firebase-admin
set SAFECITY_STORE=firestore
set SAFECITY_FIREBASE_CREDENTIALS=C:\chemin\vers\cle-firebase.json
python seed.py
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```
Collections créées : `users`, `alerts` (signalements citoyens), `camera_alerts` (détections des caméras), `cameras`, `notifications`.

> ⚠ **Non testé sur un vrai projet Firebase** : le code Firestore est vérifié contre un faux client, pas contre Firebase lui-même. Essayez-le tôt et dites-moi s'il y a une erreur.
> Limites connues : un seul serveur à la fois (pas de transactions Firestore), photos stockées sur le disque du serveur (en production : Firebase Storage), notifications consultées par l'application toutes les quelques secondes (pas de notification « push » FCM).

## Réglages (variables d'environnement)

| Variable | Rôle | Défaut |
|---|---|---|
| `SAFECITY_STORE` | `sqlite` ou `firestore` | `sqlite` |
| `SAFECITY_DATA` | dossier des données locales | `data` |
| `SAFECITY_SECRET` | clé des jetons | générée automatiquement |
| `SAFECITY_FIREBASE_CREDENTIALS` | JSON du compte de service | |
| `SAFECITY_PUBLIC_UNVERIFIED` | `true` : les citoyens voient aussi les alertes « à vérifier » | `false` |

## Structure

```
app/main.py          création de l'API
app/domain.py        rôles, statuts, transitions autorisées (LA règle métier, à lire en premier)
app/services.py      visibilité, notifications, changements de statut
app/routes/          auth, alerts (citoyen / authenticité / administrateur), staff, ingest (caméras), notifications
app/store.py         SQLite et Firestore
seed.py              données de démonstration
tests/               tests automatiques
```
