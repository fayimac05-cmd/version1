/* ScolarHub : service worker maison.
 * But : ouvrir l'application meme sans internet (comme une application installee)
 * et la demarrer vite meme avec un reseau lent.
 *
 * Principe :
 *  - reseau d'abord (on a toujours la derniere version quand internet repond vite) ;
 *  - si le reseau est lent (plus de DELAI ms) ou absent, on sert la copie gardee ;
 *  - chaque reponse reussie met a jour la copie gardee.
 * Ne touche jamais aux appels vers le serveur (Render, Supabase, OneSignal, etc.) :
 * seules les ressources du site lui-meme sont gerees ici.
 */
const CACHE = 'scolarhub-shell-v1';
const DELAI = 4000; // ms avant de servir la copie gardee si le reseau tarde
const SHELL = [
  'index.html', 'flutter_bootstrap.js', 'flutter.js', 'main.dart.js', 'manifest.json',
  'favicon.png', 'icons/Icon-192.png', 'icons/logo.png', 'icons/titre_scolarhub.png',
  'assets/AssetManifest.bin.json', 'assets/FontManifest.json',
  'assets/fonts/MaterialIcons-Regular.otf',
];

function adresse(chemin) { return new URL(chemin, self.registration.scope).href; }

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    // Chaque fichier separement : un fichier absent ne bloque pas l'installation.
    // Requete normale (pas de "reload") : on reutilise ce que la page vient de telecharger.
    await Promise.all(SHELL.map((f) => cache.add(adresse(f)).catch(() => {})));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    // Supprime les anciennes copies (dont celles de l'ancien service worker de Flutter).
    const noms = await caches.keys();
    await Promise.all(noms.filter((n) => n !== CACHE).map((n) => caches.delete(n)));
    await self.clients.claim();
  })());
});

function cleDeCache(requete) {
  // Toute navigation (adresse du site, avec ou sans ?param) correspond a la page principale.
  return requete.mode === 'navigate' ? adresse('index.html') : requete;
}

async function reseauPuisCopie(event) {
  const requete = event.request;
  const cache = await caches.open(CACHE);
  const cle = cleDeCache(requete);
  const copie = await cache.match(cle);

  const enReseau = fetch(requete).then(async (reponse) => {
    if (reponse && reponse.status === 200 && reponse.type === 'basic') {
      await cache.put(cle, reponse.clone());
    }
    return reponse;
  });

  if (!copie) return enReseau; // rien en memoire : on attend le reseau

  // Une copie existe : on la sert si le reseau echoue ou tarde trop.
  event.waitUntil(enReseau.catch(() => {})); // laisse la mise a jour se terminer en arriere-plan
  const delai = new Promise((resolve) => setTimeout(() => resolve(copie), DELAI));
  return Promise.race([enReseau.catch(() => copie), delai]);
}

self.addEventListener('fetch', (event) => {
  const requete = event.request;
  if (requete.method !== 'GET') return;
  if (requete.headers.has('range')) return; // videos / audio : laisse le navigateur faire
  const url = new URL(requete.url);
  if (url.origin !== self.location.origin) return; // serveur API, OneSignal, etc. : intact
  if (url.pathname.startsWith('/push/') || url.pathname.includes('OneSignal')) return;
  if (url.pathname.endsWith('/scolarhub_sw.js')) return;
  event.respondWith(reseauPuisCopie(event));
});
