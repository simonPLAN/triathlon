import {fixture,utilisateur,id,assert,refuse} from "./fixtures_manches.ts";
import type {PGlite} from "npm:@electric-sql/pglite@0.5.14";
const lire=(n:string)=>Deno.readTextFile(new URL("../migrations/"+n,import.meta.url));
const corrections=await lire("202611020005_corrections_resultats.sql");
const cycle=await lire("202611040002_cycle_manche_atomique.sql");
const enchainement=await lire("202611050008_enchainement_manches.sql");
const validation=await lire("202611040003_validation_resultats.sql");
const modeEquipe=await lire("202612160001_mode_equipe.sql");
const participantes=await lire("202612160002_equipes_participantes.sql");
const topes=await lire("202612170001_attribution_temps_topes.sql");

// Manche individuelle partie il y a 10 minutes, athlètes 3 et 4.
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
 `);
 await db.exec(corrections);await db.exec(cycle);await db.exec(enchainement);await db.exec(validation);
 await db.exec(`
   create function public.securite_coach_competition(p_id uuid) returns boolean
     language sql stable security definer set search_path='' as $$
     select exists(select 1 from public.competitions c where c.id=p_id and c.coach_id=auth.uid()) $$;
   create function public.saisie_resultats_epreuve_autorisee(p_id uuid) returns boolean
     language sql stable security definer set search_path='' as $$
     select public.programme_epreuve_modifiable(p_id) $$;
 `);
 await db.exec(modeEquipe);await db.exec(participantes);
 await db.exec(topes);await db.exec(topes); // réexécutable
 await utilisateur(db,1);
 await db.query("select configurer_participants_manche($1,$2::uuid[],60)",[id(30),[id(3),id(4)]]);
 await db.query("update manches set statut='en_cours',heure_depart=now()-interval '10 minutes' where id=$1",[id(30)]);
 return db;
}
async function finDelai(db:PGlite,ilYa:string){
 await db.exec("reset role");
 await db.query(`update manches set heure_premiere_arrivee=now()-interval '9 minutes',
   heure_fin_delai=now()-interval '${ilYa}' where id=$1`,[id(30)]);
 await utilisateur(db,1);
}
const arrivee=(db:PGlite,athlete:number,ilYa:string)=>db.query<{d:{position:number}}>(
 `select enregistrer_arrivee_atomique($1,$2,now()-interval '${ilYa}') d`,[id(30),id(athlete)]);

Deno.test("temps topé avant la fin du délai : attribuable pendant 5 minutes",async()=>{
 const db=await complete();try{
   await finDelai(db,"1 minute");
   const r=await arrivee(db,3,"90 seconds");
   assert(r.rows[0].d.position===1);
   await refuse(()=>arrivee(db,4,"30 seconds")); // topé après la fin du délai
 }finally{await db.close();}
});
Deno.test("délai de grâce dépassé : attribution refusée",async()=>{
 const db=await complete();try{
   await finDelai(db,"6 minutes");
   await refuse(()=>arrivee(db,3,"7 minutes"));
 }finally{await db.close();}
});
