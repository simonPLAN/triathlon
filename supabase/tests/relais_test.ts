import {fixture,utilisateur,id,assert,refuse} from "./fixtures_manches.ts";
import type {PGlite} from "npm:@electric-sql/pglite@0.5.14";
const lire=(n:string)=>Deno.readTextFile(new URL("../migrations/"+n,import.meta.url));
const corrections=await lire("202611020005_corrections_resultats.sql");
const cycle=await lire("202611040002_cycle_manche_atomique.sql");
const enchainement=await lire("202611050008_enchainement_manches.sql");
const validation=await lire("202611040003_validation_resultats.sql");
const modeEquipe=await lire("202612160001_mode_equipe.sql");
const participantes=await lire("202612160002_equipes_participantes.sql");
const relais=await lire("202612160004_temps_cumule_relais.sql");
const E1=id(50),E2=id(51);

// Même base que equipes_participantes_test.ts, plus la migration du relais.
// Les Requins : athlètes 3 et 5 (deux relais) ; les Dauphins : athlète 4 (un relais).
async function complete(){
 const db=await fixture();
 await db.exec(`
   alter table profils add column prenom text default 'Prénom',add column nom text default 'Nom';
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
 await db.exec(relais);
 await db.exec(relais); // réexécutable
 await db.exec(`
   alter table competitions disable trigger proteger_mode_competition;
   update competitions set mode_competition='equipe';
   alter table competitions enable trigger proteger_mode_competition;
   update epreuves set relais=true;
   insert into equipes(id,competition_id,nom) values('${E1}','${id(10)}','Les Requins'),('${E2}','${id(10)}','Les Dauphins');
   insert into equipe_membres(equipe_id,competition_id,athlete_id) values
     ('${E1}','${id(10)}','${id(3)}'),('${E1}','${id(10)}','${id(5)}'),('${E2}','${id(10)}','${id(4)}');
 `);
 await utilisateur(db,1);
 await db.query("select configurer_equipes_manche($1,$2::uuid[],60)",[id(30),[E1,E2]]);
 await db.query("update manches set statut='en_cours',heure_depart=now()-interval '10 seconds' where id=$1",[id(30)]);
 return db;
}
type Passage={passage:{numero_relais:number;equipe_id:string};equipe_terminee:boolean;
  nombre_relayeurs:number;resultat:{position:number;equipe_id:string}|null};
const passage=async(db:PGlite,athlete:number)=>(await db.query<{d:Passage}>(
  "select enregistrer_passage_relais($1,$2,clock_timestamp()) d",[id(30),id(athlete)])).rows[0].d;

Deno.test("relais : l'équipe arrive au passage de son dernier relayeur",async()=>{
 const db=await complete();try{
   const a=await passage(db,3);
   assert(a.passage.numero_relais===1&&a.passage.equipe_id===E1&&!a.equipe_terminee&&a.nombre_relayeurs===2);
   assert((await db.query("select 1 from resultats")).rows.length===0);
   await refuse(()=>passage(db,3));
   const b=await passage(db,4);
   assert(b.equipe_terminee&&b.resultat?.position===1&&b.resultat.equipe_id===E2);
   const c=await passage(db,5);
   assert(c.passage.numero_relais===2&&c.equipe_terminee&&c.resultat?.position===2);
   const lus=await db.query("select * from passages_relais where manche_id=$1",[id(30)]);
   assert(lus.rows.length===3);
 }finally{await db.close();}
});
Deno.test("relais : saisie refusée hors relais, hors équipe ou sans droit",async()=>{
 const db=await complete();try{
   await refuse(()=>passage(db,2));
   await utilisateur(db,2);await refuse(()=>passage(db,3));
   await db.exec("reset role");await db.exec("update epreuves set relais=false");
   await utilisateur(db,1);await refuse(()=>passage(db,3));
   await db.exec("reset role");
   assert((await db.query("select 1 from passages_relais")).rows.length===0);
   await utilisateur(db,1);
   await refuse(()=>db.query("insert into passages_relais(manche_id,equipe_id,athlete_id,numero_relais,heure_passage) values($1,$2,$3,1,now())",[id(30),E1,id(3)]));
 }finally{await db.close();}
});
Deno.test("relais : seul le dernier passage d'une équipe en course s'annule",async()=>{
 const db=await complete();try{
   await passage(db,3);
   await db.query("select annuler_passage_relais($1,$2)",[id(30),id(3)]);
   assert((await db.query("select 1 from passages_relais")).rows.length===0);
   await passage(db,5);await passage(db,3);
   await refuse(()=>db.query("select annuler_passage_relais($1,$2)",[id(30),id(3)]));
   await refuse(()=>db.query("select annuler_passage_relais($1,$2)",[id(30),id(4)]));
 }finally{await db.close();}
});
