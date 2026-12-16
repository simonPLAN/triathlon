import {fixture,utilisateur,id,assert,refuse} from "./fixtures_manches.ts";
import type {PGlite} from "npm:@electric-sql/pglite@0.5.14";
const lire=(n:string)=>Deno.readTextFile(new URL("../migrations/"+n,import.meta.url));
const corrections=await lire("202611020005_corrections_resultats.sql");
const cycle=await lire("202611040002_cycle_manche_atomique.sql");
const enchainement=await lire("202611050008_enchainement_manches.sql");
const validation=await lire("202611040003_validation_resultats.sql");
const modeEquipe=await lire("202612160001_mode_equipe.sql");
const participantes=await lire("202612160002_equipes_participantes.sql");
const E1=id(50),E2=id(51),E3=id(52);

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
 `);
 await db.exec(modeEquipe);await db.exec(participantes);
 await db.exec(`
   alter table competitions disable trigger proteger_mode_competition;
   update competitions set mode_competition='equipe';
   alter table competitions enable trigger proteger_mode_competition;
 `);
 await db.exec(`
   insert into equipes(id,competition_id,nom) values('${E1}','${id(10)}','Les Requins'),('${E2}','${id(10)}','Les Dauphins');
   insert into equipe_membres(equipe_id,competition_id,athlete_id) values
     ('${E1}','${id(10)}','${id(3)}'),('${E1}','${id(10)}','${id(5)}'),('${E2}','${id(10)}','${id(4)}');
 `);
 await utilisateur(db,1);
 return db;
}
async function configurer(db:PGlite,eq=[E1,E2]){
 await utilisateur(db,1);
 await db.query("select configurer_equipes_manche($1,$2::uuid[],60)",[id(30),eq]);
}
async function depart(db:PGlite){
 await configurer(db);
 await db.query("update manches set statut='en_cours',heure_depart=now()-interval '10 seconds' where id=$1",[id(30)]);
}
const arrivee=(db:PGlite,e:string)=>db.query<{data:{position:number;points:number;athlete_id:string|null;equipe_id:string;equipes:{nom:string}}}>(
  "select enregistrer_arrivee_equipe_atomique($1,$2,clock_timestamp()) data",[id(30),e]);

Deno.test("configuration : équipes seulement, coach responsable, mode équipe obligatoire",async()=>{
 const db=await complete();try{
   await utilisateur(db,2);await refuse(()=>db.query("select configurer_equipes_manche($1,$2::uuid[],60)",[id(30),[E1]]));
   await utilisateur(db,1);
   await refuse(()=>db.query("select configurer_participants_manche($1,$2::uuid[],60)",[id(30),[id(3)]]));
   await refuse(()=>configurer(db,[E1,E1]));
   await refuse(()=>configurer(db,[id(99)]));
   await configurer(db);
   const {rows}=await db.query<{n:number,e:number}>("select count(*)::int n,count(equipe_id)::int e from participants_manche where manche_id=$1",[id(30)]);
   assert(rows[0].n===2&&rows[0].e===2);
   await db.exec("reset role");
   await db.exec("alter table competitions disable trigger proteger_mode_competition;update competitions set mode_competition='classique';alter table competitions enable trigger proteger_mode_competition;");
   await utilisateur(db,1);
   await refuse(()=>configurer(db));
 }finally{await db.close();}
});
Deno.test("arrivée par équipe : places, points, délai, doublon, équipe non affectée",async()=>{
 const db=await complete();try{
   await depart(db);
   const a=await arrivee(db,E2);
   assert(a.rows[0].data.position===1&&a.rows[0].data.points===5);
   assert(a.rows[0].data.athlete_id===null&&a.rows[0].data.equipes.nom==="Les Dauphins");
   const b=await arrivee(db,E1);assert(b.rows[0].data.position===2&&b.rows[0].data.points===4);
   const {rows}=await db.query<{d:number}>("select extract(epoch from heure_fin_delai-heure_premiere_arrivee)::int d from manches where id=$1",[id(30)]);
   assert(rows[0].d===60);
   await refuse(()=>arrivee(db,E2));
   await utilisateur(db,2);await refuse(()=>arrivee(db,E1));
 }finally{await db.close();}
});
Deno.test("arrivée refusée pour une équipe non affectée et sans effet sur le chrono",async()=>{
 const db=await complete();try{
   await utilisateur(db,1);
   await db.exec("reset role");
   await db.query("insert into equipes(id,competition_id,nom) values($1,$2,'Hors manche')",[E3,id(10)]);
   await utilisateur(db,1);
   await depart(db);
   await refuse(()=>arrivee(db,E3));
   assert((await db.query<{h:unknown}>("select heure_premiere_arrivee h from manches")).rows[0].h===null);
   await refuse(()=>db.query("select enregistrer_arrivee_atomique($1,$2,clock_timestamp())",[id(30),id(3)]));
 }finally{await db.close();}
});
Deno.test("statut d'équipe, clôture hors délai et enchaînement de la manche suivante",async()=>{
 const db=await complete();try{
   await db.query("insert into manches(id,epreuve_id,numero,statut) values($1,$2,2,'a_venir')",[id(31),id(20)]);
   await depart(db);
   await db.query("select declarer_statut_equipe($1,$2,'abandon','Chute')",[id(30),E1]);
   await refuse(()=>arrivee(db,E1));
   await refuse(()=>db.query("select declarer_statut_equipe($1,$2,'abandon','')",[id(30),E2]));
   await refuse(()=>db.query("select declarer_statut_equipe($1,$2,'disqualifie','x')",[id(30),E1]));
   await db.exec("reset role");
   await db.query("update manches set heure_fin_delai=now()-interval '1 second',heure_premiere_arrivee=now()-interval '70 seconds' where id=$1",[id(30)]);
   await utilisateur(db,1);
   const {rows}=await db.query<{id:string}>("select cloturer_delai_manche($1) id",[id(30)]);
   assert(rows[0].id===id(31));
   const r=await db.query<{statut:string,e:string}>("select statut,equipe_id e from resultats where manche_id=$1 order by statut",[id(30)]);
   assert(r.rows.length===2&&r.rows.some(x=>x.e===E2&&x.statut==="hors_delai")&&r.rows.some(x=>x.e===E1&&x.statut==="abandon"));
   const s=await db.query<{n:number,eq:number,st:string}>("select count(*)::int n,count(p.equipe_id)::int eq,min(m.statut) st from participants_manche p join manches m on m.id=p.manche_id where p.manche_id=$1",[id(31)]);
   assert(s.rows[0].n===2&&s.rows[0].eq===2&&s.rows[0].st==="en_cours");
   await db.query("select cloturer_delai_manche($1)",[id(30)]);
   assert((await db.query("select * from resultats")).rows.length===2);
 }finally{await db.close();}
});
Deno.test("validation : chaque équipe doit avoir un résultat",async()=>{
 const db=await complete();try{
   await depart(db);
   await arrivee(db,E2);
   await db.exec("reset role");
   await db.query("update manches set statut='terminee' where id=$1",[id(30)]);
   await utilisateur(db,1);
   const rev=async()=>Number((await db.query<{r:number}>("select revision_resultats r from manches where id=$1",[id(30)])).rows[0].r);
   const r0=await rev();
   await refuse(()=>db.query("select valider_resultats_manche($1,$2)",[id(30),r0]));
   await db.exec("reset role");
   await db.query("insert into resultats(manche_id,equipe_id,points,statut) values($1,$2,0,'hors_delai')",[id(30),E1]);
   await utilisateur(db,1);
   await db.query("select valider_resultats_manche($1,$2)",[id(30),await rev()]);
 }finally{await db.close();}
});
Deno.test("intégrité : un seul type de participant, équipe supprimable seulement si libre",async()=>{
 const db=await complete();try{
   await db.exec("reset role");
   await refuse(()=>db.query("insert into resultats(manche_id,athlete_id,equipe_id,points,statut) values($1,$2,$3,0,'abandon')",[id(30),id(3),E1]));
   await refuse(()=>db.query("insert into resultats(manche_id,points,statut) values($1,0,'abandon')",[id(30)]));
   await refuse(()=>db.query("insert into participants_manche(manche_id,athlete_id,equipe_id,ordre_depart) values($1,$2,$3,1)",[id(30),id(3),E1]));
   await configurer(db);
   await refuse(()=>db.query("select supprimer_equipe($1)",[E1]));
   await db.exec("reset role");
   await db.query("delete from participants_manche");
   await utilisateur(db,1);
   await db.query("select supprimer_equipe($1)",[E1]);
   assert((await db.query("select 1 from equipes where id=$1",[E1])).rows.length===0);
 }finally{await db.close();}
});
Deno.test("compétition classique inchangée : participants individuels toujours acceptés",async()=>{
 const db=await complete();try{
   await db.exec("reset role");
   await db.exec("alter table competitions disable trigger proteger_mode_competition;update competitions set mode_competition='classique';alter table competitions enable trigger proteger_mode_competition;");
   await utilisateur(db,1);
   await db.query("select configurer_participants_manche($1,$2::uuid[],60)",[id(30),[id(4),id(3)]]);
   await refuse(()=>configurer(db));
   await db.query("update manches set statut='en_cours',heure_depart=now()-interval '10 seconds' where id=$1",[id(30)]);
   const r=await db.query<{d:{position:number}}>("select enregistrer_arrivee_atomique($1,$2,clock_timestamp()) d",[id(30),id(3)]);
   assert(r.rows[0].d.position===1);
 }finally{await db.close();}
});
