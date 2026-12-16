import { PGlite } from "npm:@electric-sql/pglite@0.5.14";

const migration = await Deno.readTextFile(
  new URL("../migrations/202612160001_mode_equipe.sql", import.meta.url),
);
const id = (n: number) =>
  "70000000-0000-4000-8000-" + n.toString().padStart(12, "0");
// 1 et 2 : coachs ; 3, 4, 5 : athlètes inscrits ; 6 : athlète non inscrit.
const COACH = 1, AUTRE_COACH = 2, A = 3, B = 4, C = 5, NON_INSCRIT = 6;
// 10 : compétition en mode équipe ; 11 : compétition classique ; 12 : équipe.
const COMP = 10, COMP_CLASSIQUE = 11, COMP_AUTRE_COACH = 12;

function assert(v: unknown, m = "Assertion échouée"): asserts v {
  if (!v) throw new Error(m);
}
async function refuse(f: () => Promise<unknown>, fragment?: string) {
  let message: string | null = null;
  try {
    await f();
  } catch (e) {
    message = String((e as Error).message ?? e);
  }
  assert(message !== null, "Accès à refuser");
  if (fragment) {
    assert(
      message!.includes(fragment),
      `Message attendu « ${fragment} », reçu « ${message} »`,
    );
  }
}

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema auth; create table auth.users(id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$
      select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    create table profils(id uuid primary key,compte_id uuid references auth.users(id),role text,est_invite boolean default false);
    create table competitions(id uuid primary key,coach_id uuid references profils,statut text not null default 'brouillon');
    create table inscriptions(
      id uuid primary key default gen_random_uuid(),
      competition_id uuid not null references competitions on delete cascade,
      athlete_id uuid not null references profils on delete cascade,
      unique(competition_id,athlete_id));
    create table resultats(athlete_id uuid references profils);
    -- Tables citées par verifier_schema_suppression_compte (cast regclass).
    create table participants_manche(athlete_id uuid references profils on delete cascade);
    create table categories_athletes(athlete_id uuid references profils on delete cascade);
    create table groupes_athletes(id uuid primary key,coach_id uuid references profils on delete cascade);
    create table groupe_athletes_membres(athlete_id uuid references profils on delete cascade);
    create table affiches_epreuve(cree_par uuid references profils on delete set null);
    create function public.preparer_suppression_compte() returns trigger language plpgsql as $$begin return old;end$$;
    create trigger preparer_suppression_compte before delete on auth.users
      for each row execute function preparer_suppression_compte();
    create function public.securite_coach_competition(p_id uuid) returns boolean
      language sql stable security definer set search_path='' as $$
      select exists(select 1 from public.competitions c where c.id=p_id and c.coach_id=auth.uid()) $$;
    insert into auth.users values
      ('${id(1)}'),('${id(2)}'),('${id(3)}'),('${id(4)}'),('${id(5)}'),('${id(6)}');
    insert into profils values
      ('${id(1)}','${id(1)}','coach',false),('${id(2)}','${id(2)}','coach',false),
      ('${id(3)}','${id(3)}','athlete',false),('${id(4)}','${id(4)}','athlete',false),
      ('${id(5)}','${id(5)}','athlete',false),('${id(6)}','${id(6)}','athlete',false);
    insert into competitions values
      ('${id(COMP)}','${id(COACH)}','brouillon'),
      ('${id(COMP_CLASSIQUE)}','${id(COACH)}','brouillon'),
      ('${id(COMP_AUTRE_COACH)}','${id(AUTRE_COACH)}','brouillon');
    insert into inscriptions(competition_id,athlete_id) values
      ('${id(COMP)}','${id(A)}'),('${id(COMP)}','${id(B)}'),('${id(COMP)}','${id(C)}'),
      ('${id(COMP_CLASSIQUE)}','${id(A)}'),('${id(COMP_AUTRE_COACH)}','${id(A)}');
    grant usage on schema public,auth to authenticated,anon;
    grant select on profils,competitions,inscriptions to authenticated;
  `);
  await db.exec(migration);
  // Les compétitions 10 et 12 passent en mode équipe (la 11 reste classique).
  await db.exec(
    `update competitions set mode_competition='equipe' where id in ('${id(COMP)}','${id(COMP_AUTRE_COACH)}')`,
  );
  return db;
}

async function asUser(db: PGlite, n: number | null) {
  await db.exec("reset role");
  await db.query("select set_config('request.jwt.claim.sub',$1,false)", [
    n === null ? "" : id(n),
  ]);
  await db.exec("set role authenticated");
}

type Equipe = { id: string; nom: string; athlete_ids: string[] };
async function enregistrer(
  db: PGlite,
  competition: number,
  equipeId: string | null,
  nom: string,
  athletes: number[],
) {
  const r = await db.query<{ data: Equipe }>(
    "select enregistrer_equipe($1,$2,$3,$4::uuid[]) data",
    [id(competition), equipeId, nom, athletes.map(id)],
  );
  return r.rows[0].data;
}
async function membres(db: PGlite, equipeId: string) {
  await db.exec("reset role");
  const r = await db.query<{ athlete_id: string }>(
    "select athlete_id from equipe_membres where equipe_id=$1 order by athlete_id",
    [equipeId],
  );
  return r.rows.map((x) => x.athlete_id);
}

Deno.test("le coach crée une équipe nommée avec des athlètes inscrits", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    const e = await enregistrer(db, COMP, null, "  Les Requins  ", [A, B]);
    assert(e.nom === "Les Requins", "le nom doit être nettoyé");
    assert(e.athlete_ids.length === 2);
    const lues = await db.query<{ nom: string }>("select nom from equipes");
    assert(lues.rows.length === 1 && lues.rows[0].nom === "Les Requins");
    const lesMembres = await db.query("select * from equipe_membres");
    assert(lesMembres.rows.length === 2);
  } finally {
    await db.close();
  }
});

Deno.test("la création est refusée hors mode équipe, hors propriétaire ou par un athlète", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    await refuse(
      () => enregistrer(db, COMP_CLASSIQUE, null, "Équipe 1", [A]),
      "n’est pas en mode équipe",
    );
    await refuse(() => enregistrer(db, COMP_AUTRE_COACH, null, "Équipe 1", [A]));
    await asUser(db, AUTRE_COACH);
    await refuse(() => enregistrer(db, COMP, null, "Équipe 1", [A]));
    await asUser(db, A);
    await refuse(() => enregistrer(db, COMP, null, "Équipe 1", [A]));
    await asUser(db, null);
    await refuse(() => enregistrer(db, COMP, null, "Équipe 1", [A]));
  } finally {
    await db.close();
  }
});

Deno.test("validations : nom, liste vide, doublons, non-inscrit, autre équipe, nom déjà pris", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    await refuse(() => enregistrer(db, COMP, null, "X", [A]), "entre 2 et 60");
    await refuse(
      () => enregistrer(db, COMP, null, "x".repeat(61), [A]),
      "entre 2 et 60",
    );
    await refuse(() => enregistrer(db, COMP, null, "Vide", []), "vide ou contient");
    await refuse(
      () => enregistrer(db, COMP, null, "Doublon", [A, A]),
      "vide ou contient",
    );
    await refuse(
      () => enregistrer(db, COMP, null, "Intrus", [A, NON_INSCRIT]),
      "inscrit à la compétition",
    );
    await enregistrer(db, COMP, null, "Requins", [A]);
    await refuse(
      () => enregistrer(db, COMP, null, "Autres", [A, B]),
      "déjà à une autre équipe",
    );
    await refuse(() => enregistrer(db, COMP, null, "requins", [B]));
    await refuse(() => enregistrer(db, COMP, null, "  REQUINS ", [C]));
    const n = await db.query<{ n: number }>("select count(*)::int n from equipes");
    assert(n.rows[0].n === 1, "aucune équipe parasite ne doit rester");
  } finally {
    await db.close();
  }
});

Deno.test("la taille maximale configurée est appliquée", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    const trio = await enregistrer(db, COMP, null, "Trio", [A, B, C]);
    await db.exec("reset role");
    // Une équipe existante plus grande que la nouvelle limite bloque le changement.
    await refuse(
      () =>
        db.exec(
          `update competitions set taille_equipe_max=2 where id='${id(COMP)}'`,
        ),
      "dépasse déjà",
    );
    await asUser(db, COACH);
    await db.query("select supprimer_equipe($1)", [trio.id]);
    await db.exec("reset role");
    await db.exec(
      `update competitions set taille_equipe_max=2 where id='${id(COMP)}'`,
    );
    await asUser(db, COACH);
    await refuse(
      () => enregistrer(db, COMP, null, "Trop grande", [A, B, C]),
      "dépasser 2",
    );
    await enregistrer(db, COMP, null, "Duo", [A, B]);
    // Valeur hors bornes (1) et taille sur une compétition classique : refusées.
    await db.exec("reset role");
    await refuse(() =>
      db.exec(
        `update competitions set taille_equipe_max=1 where id='${id(COMP_AUTRE_COACH)}'`,
      )
    );
    await refuse(() =>
      db.exec(
        `update competitions set taille_equipe_max=5 where id='${id(COMP_CLASSIQUE)}'`,
      )
    );
  } finally {
    await db.close();
  }
});

Deno.test("modification : renommage, remplacement des membres, membre libéré réutilisable", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    const e = await enregistrer(db, COMP, null, "Requins", [A, B]);
    const e2 = await enregistrer(db, COMP, e.id, "Gros Requins", [B, C]);
    assert(e2.id === e.id && e2.nom === "Gros Requins");
    assert((await membres(db, e.id)).length === 2);
    await asUser(db, COACH);
    // A a été libéré par le remplacement : une équipe inconnue est refusée,
    // puis A rejoint une autre équipe.
    await refuse(
      () => enregistrer(db, COMP, "00000000-0000-4000-8000-000000000999", "Fantôme", [A]),
      "introuvable",
    );
    await enregistrer(db, COMP, null, "Dauphins", [A]);
    // Conserver son propre nom et ses propres membres reste possible.
    await enregistrer(db, COMP, e.id, "Gros Requins", [B, C]);
  } finally {
    await db.close();
  }
});

Deno.test("suppression : propriétaire seulement, membres supprimés, athlètes conservés", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    const e = await enregistrer(db, COMP, null, "Requins", [A, B]);
    await asUser(db, AUTRE_COACH);
    await refuse(
      () => db.query("select supprimer_equipe($1)", [e.id]),
      "introuvable",
    );
    await asUser(db, A);
    await refuse(() => db.query("select supprimer_equipe($1)", [e.id]));
    await asUser(db, COACH);
    await db.query("select supprimer_equipe($1)", [e.id]);
    await db.exec("reset role");
    const equipes = await db.query("select * from equipes");
    const lesMembres = await db.query("select * from equipe_membres");
    const inscrits = await db.query(
      `select * from inscriptions where competition_id='${id(COMP)}'`,
    );
    assert(equipes.rows.length === 0 && lesMembres.rows.length === 0);
    assert(inscrits.rows.length === 3, "les inscriptions sont conservées");
  } finally {
    await db.close();
  }
});

Deno.test("les équipes se figent quand la compétition démarre", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    const e = await enregistrer(db, COMP, null, "Requins", [A]);
    await db.exec("reset role");
    await db.exec(`update competitions set statut='ouverte' where id='${id(COMP)}'`);
    await asUser(db, COACH);
    await enregistrer(db, COMP, e.id, "Requins 2", [A, B]);
    await db.exec("reset role");
    await db.exec(`update competitions set statut='en_cours' where id='${id(COMP)}'`);
    await asUser(db, COACH);
    await refuse(
      () => enregistrer(db, COMP, e.id, "Requins 3", [A]),
      "démarrée",
    );
    await refuse(() => enregistrer(db, COMP, null, "Nouvelle", [C]), "démarrée");
    await refuse(() => db.query("select supprimer_equipe($1)", [e.id]), "démarrée");
  } finally {
    await db.close();
  }
});

Deno.test("le mode ne change qu'en brouillon et sans équipe", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    await enregistrer(db, COMP, null, "Requins", [A]);
    await db.exec("reset role");
    await refuse(
      () =>
        db.exec(
          `update competitions set mode_competition='classique' where id='${id(COMP)}'`,
        ),
      "Supprime d’abord les équipes",
    );
    // Compétition classique sans équipe : changement possible en brouillon...
    await db.exec(
      `update competitions set mode_competition='equipe' where id='${id(COMP_CLASSIQUE)}'`,
    );
    await db.exec(
      `update competitions set mode_competition='classique' where id='${id(COMP_CLASSIQUE)}'`,
    );
    // ... mais plus une fois ouverte.
    await db.exec(`update competitions set statut='ouverte' where id='${id(COMP_CLASSIQUE)}'`);
    await refuse(
      () =>
        db.exec(
          `update competitions set mode_competition='equipe' where id='${id(COMP_CLASSIQUE)}'`,
        ),
      "en brouillon",
    );
    await refuse(() =>
      db.exec(
        `update competitions set mode_competition='autre' where id='${id(COMP)}'`,
      )
    );
    await refuse(() =>
      db.exec(
        `update competitions set taille_equipe_max=5 where id='${id(COMP_CLASSIQUE)}'`,
      )
    );
  } finally {
    await db.close();
  }
});

Deno.test("lecture : seul le coach propriétaire voit ses équipes, aucune écriture directe", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    const e = await enregistrer(db, COMP, null, "Requins", [A, B]);
    const vu = async (n: number | null, table: string) => {
      await asUser(db, n);
      return (await db.query(`select * from ${table}`)).rows.length;
    };
    assert((await vu(COACH, "equipes")) === 1);
    assert((await vu(COACH, "equipe_membres")) === 2);
    for (const n of [AUTRE_COACH, A, NON_INSCRIT]) {
      assert((await vu(n, "equipes")) === 0, `équipes visibles pour ${n}`);
      assert((await vu(n, "equipe_membres")) === 0, `membres visibles pour ${n}`);
    }
    assert((await vu(null, "equipes")) === 0, "utilisateur sans identité");
    assert((await vu(null, "equipe_membres")) === 0, "utilisateur sans identité");
    await asUser(db, COACH);
    await refuse(() =>
      db.query("insert into equipes(competition_id,nom) values($1,'Direct')", [
        id(COMP),
      ])
    );
    await refuse(() => db.query("update equipes set nom='Hack' where id=$1", [e.id]));
    await refuse(() => db.query("delete from equipe_membres"));
    await refuse(() => db.query("delete from equipes"));
  } finally {
    await db.close();
  }
});

Deno.test("désinscription, suppression de compte et de compétition nettoient les équipes", async () => {
  const db = await fixture();
  try {
    await asUser(db, COACH);
    const e = await enregistrer(db, COMP, null, "Requins", [A, B, C]);
    await db.exec("reset role");
    await db.exec("select verifier_schema_suppression_compte()");
    await db.query("delete from inscriptions where competition_id=$1 and athlete_id=$2", [
      id(COMP),
      id(A),
    ]);
    assert((await membres(db, e.id)).length === 2, "désinscription => membre retiré");
    await db.query("delete from profils where id=$1", [id(B)]);
    assert((await membres(db, e.id)).length === 1, "compte supprimé => membre retiré");
    await db.exec("select verifier_schema_suppression_compte()");
    await db.query("delete from competitions where id=$1", [id(COMP)]);
    const r = await db.query("select * from equipes");
    assert(r.rows.length === 0, "compétition supprimée => équipes supprimées");
    // Une référence inconnue vers inscriptions doit toujours bloquer l'audit.
    await db.exec(
      "create table reference_inconnue(c uuid,a uuid,foreign key(c,a) references inscriptions(competition_id,athlete_id))",
    );
    await refuse(() => db.exec("select verifier_schema_suppression_compte()"));
  } finally {
    await db.close();
  }
});
