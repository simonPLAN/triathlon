import {fixture,utilisateur,id,assert,refuse} from "./fixtures_manches.ts";
import type {PGlite} from "npm:@electric-sql/pglite@0.5.14";
const lire=(n:string)=>Deno.readTextFile(new URL("../migrations/"+n,import.meta.url));
const corrections=await lire("202611020005_corrections_resultats.sql");
const cycle=await lire("202611040002_cycle_manche_atomique.sql");
const enchainement=await lire("202611050008_enchainement_manches.sql");
const validation=await lire("202611040003_validation_resultats.sql");
const modeEquipe=await lire("202612160001_mode_equipe.sql");
const participantes=await lire("202612160002_equipes_participantes.sql");
const migration=await lire("202612170002_equipes_corrections_delegation.sql");
const E1=id(50),E2=id(51);

// Même base que equipes_participantes_test.ts, plus les corrections d’équipe.
// Les Requins : athlètes 3 et 5 (deux relais) ; les Dauphins : athlète 4 (un relais).
async function complete(){
 const db=await fixture();
 await db.exec(`
   alter table profils add column prenom text default 'Prénom',add column nom text default 'Nom',
     add column pseudo text default 'pseudo';
   alter table competitions add column demarrage_automatique_manche_suivante boolean default true;
   alter table epreuves add column duree_limite_secondes integer default 60;
   alter table manches add column heure_depart timestamptz,add column heure_premiere_arrivee timestamptz,
     add column heure_fin_delai timestamptz,add column date_creation timestamptz default now();
   alter table resultats alter column id set default gen_random_uuid();
   alter table resultats add column position integer,add column points integer not null default 0,
     add column heure_arrivee timestamptz,add column temps_total_millisecondes bigint,
     add column ecart_premier_millisecondes bigint,add column statut text not null default 'arrive',
     add column commentaire text,add column date_publication timestamptz,
     add column date_creation timestamptz default now(),add column date_modification timestamptz default now(),
     add unique(manche_id,athlete_id);
   alter table inscriptions add unique(competition_id,athlete_id);
   insert into auth.users values('${id(1)}'),('${id(2)}'),('${id(3)}'),('${id(4)}'),('${id(5)}');
   insert into profils values('${id(5)}','${id(5)}','athlete',false);
   insert into inscriptions values('${id(10)}','${id(5)}');
 `);
 await db.exec(corrections);await db.exec(cycle);await db.exec(enchainement);await db.exec(validation);
 await db.exec(`
   create function public.securite_coach_competition(p_id uuid) returns boolean
     language sql stable security definer set search_path='' as $$
     select exists(select 1 from public.competitions c where c.id=p_id and c.coach_id=auth.uid()) $$;
   create function public.saisie_resultats_epreuve_autorisee(p_id uuid) returns boolean
     language sql stable security definer set search_path='' as $$
     select public.programme_epreuve_modifiable(p_id) $$;
   create function public.securite_resultat_visible(p_manche_id uuid) returns boolean
     language sql stable security definer set search_path='' as $$
     select exists(select 1 from public.manches m join public.epreuves e on e.id=m.epreuve_id
       where m.id=p_manche_id and public.securite_coach_competition(e.competition_id)) $$;
 `);
 await db.exec(modeEquipe);await db.exec(participantes);
 await db.exec(migration);
 await db.exec(migration); // réexécutable
 await db.exec(`
   alter table competitions disable trigger proteger_mode_competition;
   update competitions set mode_competition='equipe';
   alter table competitions enable trigger proteger_mode_competition;
   insert into equipes(id,competition_id,nom) values('${E1}','${id(10)}','Les Requins'),('${E2}','${id(10)}','Les Dauphins');
   insert into equipe_membres(equipe_id,competition_id,athlete_id) values
     ('${E1}','${id(10)}','${id(3)}'),('${E1}','${id(10)}','${id(5)}'),('${E2}','${id(10)}','${id(4)}');
 `);
 await utilisateur(db,1);
 await db.query("select configurer_equipes_manche($1,$2::uuid[],60)",[id(30),[E1,E2]]);
 await db.query("update manches set statut='en_cours',heure_depart=now()-interval '10 seconds' where id=$1",[id(30)]);
 return db;
}
const revision=async(db:PGlite)=>Number((await db.query<{r:number}>(
  "select revision_resultats r from manches where id=$1",[id(30)])).rows[0].r);
type Ligne={equipe_id:string|null;position:number|null;statut:string;equipes?:{nom:string}};

Deno.test("correction d'équipe : saisie manuelle au temps, reclassement et noms d'équipe",async()=>{
 const db=await complete();try{
   await db.query("select enregistrer_arrivee_equipe_atomique($1,$2,clock_timestamp())",[id(30),E2]);
   await db.exec("reset role");
   await db.query("update manches set statut='terminee' where id=$1",[id(30)]);
   await utilisateur(db,1);
   const r=await db.query<{d:{resultats:Ligne[]}}>(
     "select editer_resultat_equipe_manche($1,$2,null,$3,'arrive','temps',null,5000,'Oubli',false) d",
     [id(30),E1,await revision(db)]);
   const lignes=r.rows[0].d.resultats;
   assert(lignes.length===2);
   assert(lignes[0].equipe_id===E1&&lignes[0].position===1&&lignes[0].equipes?.nom==="Les Requins");
   assert(lignes[1].equipe_id===E2&&lignes[1].position===2);
   const rev=await revision(db);
   // Une équipe déjà classée ne peut pas recevoir un second résultat.
   await refuse(()=>db.query(
     "select editer_resultat_equipe_manche($1,$2,null,$3,'abandon','decaler',null,null,null,false)",
     [id(30),E2,rev]));
   // Les athlètes passent toujours par l'ancienne signature.
   await refuse(()=>db.query(
     "select editer_resultat_manche($1,$2,null,$3,'abandon','decaler',null,null,null,false)",
     [id(30),id(3),rev]));
 }finally{await db.close();}
});
Deno.test("saisie déléguée : équipes de la manche et membres, réservées aux coachs autorisés",async()=>{
 const db=await complete();try{
   const {rows}=await db.query<{e:{nom:string;membres:{id:string}[]}}>(
     "select e from lister_equipes_manche_delegue($1) e",[id(30)]);
   assert(rows.length===2);
   const requins=rows.find(x=>x.e.nom==="Les Requins");
   assert(requins?.e.membres.length===2);
   await utilisateur(db,2);
   await refuse(()=>db.query("select * from lister_equipes_manche_delegue($1)",[id(30)]));
 }finally{await db.close();}
});
