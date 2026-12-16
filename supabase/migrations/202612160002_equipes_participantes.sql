-- Mode équipe, étape 2 : les équipes deviennent les participants des manches.
-- Une équipe = un participant : une affectation, une arrivée (un chrono), une place.
-- Le barème par place (5-4-3-2-1) est inchangé, appliqué aux places d'équipes.
-- Les compétitions classiques ne changent pas : athlete_id reste utilisé.
begin;

-- ---------------------------------------------------------------- schéma
alter table public.participants_manche
  add column if not exists id uuid not null default gen_random_uuid();
alter table public.participants_manche
  add column if not exists equipe_id uuid references public.equipes(id);
alter table public.participants_manche drop constraint if exists participants_manche_pkey;
alter table public.participants_manche add primary key (id);
alter table public.participants_manche alter column athlete_id drop not null;
alter table public.participants_manche
  drop constraint if exists participants_manche_un_seul_participant;
alter table public.participants_manche
  add constraint participants_manche_un_seul_participant
  check (num_nonnulls(athlete_id,equipe_id)=1);
create unique index if not exists participants_manche_athlete_unique
  on public.participants_manche(manche_id,athlete_id) where athlete_id is not null;
create unique index if not exists participants_manche_equipe_unique
  on public.participants_manche(manche_id,equipe_id) where equipe_id is not null;
create index if not exists participants_manche_equipe_idx
  on public.participants_manche(equipe_id) where equipe_id is not null;

alter table public.resultats
  add column if not exists equipe_id uuid references public.equipes(id);
alter table public.resultats alter column athlete_id drop not null;
alter table public.resultats drop constraint if exists resultats_un_seul_participant;
alter table public.resultats
  add constraint resultats_un_seul_participant
  check (num_nonnulls(athlete_id,equipe_id)=1);
create unique index if not exists resultats_manche_equipe_unique
  on public.resultats(manche_id,equipe_id) where equipe_id is not null;

-- ------------------------------------------------- équipes d'une manche
create or replace function public.configurer_equipes_manche(
  p_manche_id uuid,p_equipe_ids uuid[],p_duree_limite_secondes integer)
returns void language plpgsql security definer set search_path='' as $$
declare v_m public.manches; v_competition uuid; v_mode text; v_total integer;
begin
  select * into v_m from public.manches where id=p_manche_id for update;
  if not found or not public.programme_epreuve_modifiable(v_m.epreuve_id) then
    raise exception 'Cette manche ne peut pas être configurée.' using errcode='42501';
  end if;
  if v_m.statut <> 'a_venir' then
    raise exception 'Les affectations et le délai sont figés après le départ.';
  end if;
  select e.competition_id,c.mode_competition into v_competition,v_mode
    from public.epreuves e join public.competitions c on c.id=e.competition_id
    where e.id=v_m.epreuve_id;
  if v_mode <> 'equipe' then
    raise exception 'Cette compétition n’est pas en mode équipe.' using errcode='22023';
  end if;
  v_total:=coalesce(cardinality(p_equipe_ids),0);
  if v_total=0 or exists(select 1 from unnest(p_equipe_ids) x where x is null)
    or (select count(distinct x) from unnest(p_equipe_ids) x) <> v_total then
    raise exception 'Choisis au moins une équipe, sans doublon.';
  end if;
  if p_duree_limite_secondes is null or p_duree_limite_secondes not between 1 and 86400 then
    raise exception 'Le délai doit être compris entre 1 et 86400 secondes.';
  end if;
  if exists(select 1 from unnest(p_equipe_ids) x where not exists(
      select 1 from public.equipes q where q.id=x and q.competition_id=v_competition)) then
    raise exception 'Toutes les équipes doivent appartenir à cette compétition.';
  end if;
  if exists(select 1 from unnest(p_equipe_ids) x where not exists(
      select 1 from public.equipe_membres mb where mb.equipe_id=x)) then
    raise exception 'Une équipe sans membre ne peut pas participer.';
  end if;
  delete from public.participants_manche where manche_id=p_manche_id;
  insert into public.participants_manche(manche_id,equipe_id,ordre_depart)
    select p_manche_id,x,position::integer from unnest(p_equipe_ids) with ordinality p(x,position);
  update public.manches set participants_definis=true,duree_limite_secondes=p_duree_limite_secondes,
    date_modification=now() where id=p_manche_id;
end $$;
revoke all on function public.configurer_equipes_manche(uuid,uuid[],integer) from public,anon;
grant execute on function public.configurer_equipes_manche(uuid,uuid[],integer) to authenticated;

-- La configuration individuelle est refusée en mode équipe.
create or replace function public.configurer_participants_manche(
  p_manche_id uuid,p_athlete_ids uuid[],p_duree_limite_secondes integer)
returns void language plpgsql security definer set search_path='' as $$
declare v_m public.manches; v_competition uuid; v_mode text; v_total integer;
begin
  select * into v_m from public.manches where id=p_manche_id for update;
  if not found or not public.programme_epreuve_modifiable(v_m.epreuve_id) then
    raise exception 'Cette manche ne peut pas être configurée.' using errcode='42501';
  end if;
  if v_m.statut <> 'a_venir' then raise exception 'Les affectations et le délai sont figés après le départ.'; end if;
  select e.competition_id,c.mode_competition into v_competition,v_mode
    from public.epreuves e join public.competitions c on c.id=e.competition_id
    where e.id=v_m.epreuve_id;
  if v_mode = 'equipe' then
    raise exception 'En mode équipe, les participants sont les équipes.' using errcode='22023';
  end if;
  v_total:=coalesce(cardinality(p_athlete_ids),0);
  if v_total=0 or exists(select 1 from unnest(p_athlete_ids) x where x is null)
    or (select count(distinct x) from unnest(p_athlete_ids) x) <> v_total then
    raise exception 'Choisis au moins un participant, sans doublon.';
  end if;
  if p_duree_limite_secondes is null or p_duree_limite_secondes not between 1 and 86400 then
    raise exception 'Le délai doit être compris entre 1 et 86400 secondes.';
  end if;
  if exists(select 1 from unnest(p_athlete_ids) x where not exists(
      select 1 from public.inscriptions i where i.competition_id=v_competition and i.athlete_id=x)) then
    raise exception 'Tous les participants doivent être inscrits à cette compétition.';
  end if;
  delete from public.participants_manche where manche_id=p_manche_id;
  insert into public.participants_manche(manche_id,athlete_id,ordre_depart)
    select p_manche_id,x,position::integer from unnest(p_athlete_ids) with ordinality p(x,position);
  update public.manches set participants_definis=true,duree_limite_secondes=p_duree_limite_secondes,
    date_modification=now() where id=p_manche_id;
end $$;

-- Départ : les contrôles d'inscription ne concernent que les participants individuels.
create or replace function public.verifier_configuration_manche()
returns trigger language plpgsql set search_path='' as $$
begin
  if old.statut <> 'a_venir' and (new.participants_definis is distinct from old.participants_definis
      or new.duree_limite_secondes is distinct from old.duree_limite_secondes) then
    raise exception 'Les affectations et le délai sont figés après le départ.';
  end if;
  if current_user in ('anon','authenticated') and
    (new.participants_definis is distinct from old.participants_definis
      or new.duree_limite_secondes is distinct from old.duree_limite_secondes) then
    raise exception 'Utiliser la configuration vérifiée de la manche.' using errcode='42501';
  end if;
  if old.statut='a_venir' and new.statut='en_cours' then
    perform 1 from public.epreuves where id=new.epreuve_id for update;
    if exists(select 1 from public.manches where epreuve_id=new.epreuve_id and id<>new.id
        and (statut='en_cours' or (numero<new.numero and statut not in ('terminee','annulee')))) then
      raise exception 'Termine les manches précédentes et toute manche en cours avant ce départ.';
    end if;
    if not new.participants_definis or not exists(select 1 from public.participants_manche where manche_id=new.id) then
      raise exception 'Configurer les participants avant de démarrer la manche.';
    end if;
    if exists(select 1 from public.participants_manche p
      join public.epreuves e on e.id=new.epreuve_id
      where p.manche_id=new.id and p.athlete_id is not null
        and not exists(select 1 from public.inscriptions i
        where i.competition_id=e.competition_id and i.athlete_id=p.athlete_id)) then
      raise exception 'Une inscription a changé. Vérifier les participants avant le départ.';
    end if;
    if exists(select 1 from public.participants_manche p
      join public.epreuves e on e.id=new.epreuve_id
      where p.manche_id=new.id and p.equipe_id is not null
        and (not exists(select 1 from public.equipes q
              where q.id=p.equipe_id and q.competition_id=e.competition_id)
          or not exists(select 1 from public.equipe_membres mb where mb.equipe_id=p.equipe_id))) then
      raise exception 'Une équipe a changé. Vérifier les participants avant le départ.';
    end if;
  end if;
  return new;
end $$;

create or replace function public.verifier_participant_resultat()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_definis boolean;
begin
  select participants_definis into v_definis from public.manches where id=new.manche_id for update;
  if v_definis and new.athlete_id is not null and not exists(select 1 from public.participants_manche
      where manche_id=new.manche_id and athlete_id=new.athlete_id) then
    raise exception 'Cet athlète n’est pas affecté à cette manche.';
  end if;
  if v_definis and new.equipe_id is not null and not exists(select 1 from public.participants_manche
      where manche_id=new.manche_id and equipe_id=new.equipe_id) then
    raise exception 'Cette équipe n’est pas affectée à cette manche.';
  end if;
  return new;
end $$;

-- ------------------------------------------------------- chronométrage
create or replace function public.enregistrer_arrivee_equipe_atomique(
  p_manche_id uuid,p_equipe_id uuid,p_heure_arrivee timestamptz
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_m public.manches; v_r public.resultats; v_position integer;
  v_duree integer; v_premiere timestamptz; v_reponse jsonb;
begin
  select * into v_m from public.manches where id=p_manche_id for update;
  if not found or not public.saisie_resultats_epreuve_autorisee(v_m.epreuve_id) then
    raise exception 'Tu ne peux pas saisir cette arrivée.' using errcode='42501';
  end if;
  if v_m.statut<>'en_cours' or v_m.heure_depart is null or v_m.resultats_publies then
    raise exception 'La manche doit être en cours.';
  end if;
  if not exists(select 1 from public.participants_manche where manche_id=p_manche_id and equipe_id=p_equipe_id) then
    raise exception 'Cette équipe n’est pas affectée à cette manche.';
  end if;
  if p_heure_arrivee is null or p_heure_arrivee<v_m.heure_depart
    or p_heure_arrivee>clock_timestamp()+interval '2 minutes' then
    raise exception 'Horaire d’arrivée invalide. Vérifie l’horloge de l’appareil puis actualise.';
  end if;
  if v_m.heure_fin_delai is not null and
    (p_heure_arrivee>=v_m.heure_fin_delai or clock_timestamp()>=v_m.heure_fin_delai) then
    raise exception 'Le délai est écoulé : aucune nouvelle arrivée.';
  end if;
  if exists(select 1 from public.resultats where manche_id=p_manche_id and equipe_id=p_equipe_id) then
    raise exception 'Un résultat existe déjà pour cette équipe.';
  end if;
  select count(*)+1 into v_position from public.resultats where manche_id=p_manche_id and statut='arrive';
  select coalesce(v_m.duree_limite_secondes,e.duree_limite_secondes)
    into v_duree from public.epreuves e where e.id=v_m.epreuve_id;
  v_premiere:=coalesce(v_m.heure_premiere_arrivee,p_heure_arrivee);
  if v_m.heure_premiere_arrivee is null then
    update public.manches set heure_premiere_arrivee=v_premiere,
      heure_fin_delai=v_premiere+make_interval(secs=>v_duree),date_modification=now()
      where id=p_manche_id;
  end if;
  insert into public.resultats(manche_id,equipe_id,position,points,heure_arrivee,
    temps_total_millisecondes,ecart_premier_millisecondes,statut)
    values(p_manche_id,p_equipe_id,v_position,greatest(6-v_position,0),p_heure_arrivee,
      round(extract(epoch from (p_heure_arrivee-v_m.heure_depart))*1000),
      round(extract(epoch from (p_heure_arrivee-v_premiere))*1000),'arrive')
    returning * into v_r;
  select to_jsonb(v_r)||jsonb_build_object('equipes',
    jsonb_build_object('id',q.id,'nom',q.nom))
    into v_reponse from public.equipes q where q.id=p_equipe_id;
  return v_reponse;
end $$;

create or replace function public.declarer_statut_equipe(
  p_manche_id uuid,p_equipe_id uuid,p_statut text,p_motif text
) returns void language plpgsql security definer set search_path='' as $$
declare v_m public.manches;
begin
  select * into v_m from public.manches where id=p_manche_id for update;
  if not found or not public.saisie_resultats_epreuve_autorisee(v_m.epreuve_id) then
    raise exception 'Cette manche ne peut pas être modifiée.' using errcode='42501';
  end if;
  if v_m.statut<>'en_cours' or v_m.resultats_publies then
    raise exception 'La manche doit être en cours.';
  end if;
  if p_statut is null or p_statut not in ('abandon','disqualifie')
    or length(trim(coalesce(p_motif,''))) not between 1 and 800 then
    raise exception 'Choisis un statut et indique son motif.';
  end if;
  if not exists(select 1 from public.participants_manche where manche_id=p_manche_id and equipe_id=p_equipe_id) then
    raise exception 'Cette équipe n’est pas affectée à cette manche.';
  end if;
  if exists(select 1 from public.resultats where manche_id=p_manche_id and equipe_id=p_equipe_id) then
    raise exception 'Un résultat existe déjà : utilise la correction après la fin de la manche.';
  end if;
  insert into public.resultats(manche_id,equipe_id,points,statut,commentaire)
    values(p_manche_id,p_equipe_id,0,p_statut,trim(p_motif));
end $$;

revoke all on function public.enregistrer_arrivee_equipe_atomique(uuid,uuid,timestamptz) from public,anon;
revoke all on function public.declarer_statut_equipe(uuid,uuid,text,text) from public,anon;
grant execute on function public.enregistrer_arrivee_equipe_atomique(uuid,uuid,timestamptz) to authenticated;
grant execute on function public.declarer_statut_equipe(uuid,uuid,text,text) to authenticated;

-- ------------------------------------------------ clôture / enchaînement
create or replace function public.cloturer_manche_interne(p_manche_id uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  v_m public.manches;
  v_suivante public.manches;
  v_automatique boolean;
begin
  select * into v_m from public.manches where id=p_manche_id for update;
  if not found then raise exception 'Manche introuvable.'; end if;
  if v_m.statut='terminee' then return v_m.id; end if;
  if v_m.statut<>'en_cours' or v_m.heure_fin_delai is null
    or clock_timestamp()<v_m.heure_fin_delai then
    raise exception 'Le délai n’est pas écoulé.';
  end if;

  insert into public.resultats(manche_id,athlete_id,equipe_id,points,statut,commentaire)
    select v_m.id,p.athlete_id,p.equipe_id,0,'hors_delai',
      'Délai dépassé à la fin de la manche.'
    from public.participants_manche p
    where p.manche_id=v_m.id
      and not exists(
        select 1 from public.resultats r
        where r.manche_id=v_m.id
          and r.athlete_id is not distinct from p.athlete_id
          and r.equipe_id is not distinct from p.equipe_id
      );

  update public.manches
    set statut='terminee',date_modification=now()
    where id=v_m.id;

  select c.demarrage_automatique_manche_suivante
    into v_automatique
    from public.competitions c
    join public.epreuves e on e.competition_id=c.id
    where e.id=v_m.epreuve_id;

  if v_automatique then
    select * into v_suivante
      from public.manches
      where epreuve_id=v_m.epreuve_id
        and numero>v_m.numero
        and statut='a_venir'
      order by numero,id
      limit 1 for update;

    if found then
      if not v_suivante.participants_definis then
        insert into public.participants_manche(
          manche_id,athlete_id,equipe_id,ordre_depart
        )
          select v_suivante.id,p.athlete_id,p.equipe_id,p.ordre_depart
          from public.participants_manche p
          where p.manche_id=v_m.id
          order by p.ordre_depart;

        update public.manches
          set participants_definis=true,
              duree_limite_secondes=coalesce(
                v_suivante.duree_limite_secondes,
                v_m.duree_limite_secondes
              ),
              date_modification=now()
          where id=v_suivante.id
          returning * into v_suivante;
      end if;

      if v_suivante.participants_definis
        and v_suivante.duree_limite_secondes is not null
        and exists(
          select 1 from public.participants_manche
          where manche_id=v_suivante.id
        )
        and not exists(
          select 1 from public.manches
          where epreuve_id=v_m.epreuve_id and statut='en_cours'
        ) then
        update public.manches
          set statut='en_cours',
              heure_depart=clock_timestamp(),
              date_modification=now()
          where id=v_suivante.id;
        return v_suivante.id;
      end if;
    end if;
  end if;

  return v_m.id;
end $$;
revoke all on function public.cloturer_manche_interne(uuid)
  from public,anon,authenticated;

-- ------------------------------------------------------------ validation
create or replace function public.valider_resultats_manche(
  p_manche_id uuid,p_revision bigint
) returns void language plpgsql security definer set search_path='' as $$
declare v_m public.manches;
begin
  v_m:=public.verifier_edition_resultats(p_manche_id,p_revision);
  if not public.programme_epreuve_modifiable(v_m.epreuve_id) then
    raise exception 'Seul le coach responsable peut valider le classement.' using errcode='42501';
  end if;
  if v_m.resultats_publies then raise exception 'Ce classement est déjà publié.'; end if;
  if not exists(select 1 from public.resultats where manche_id=p_manche_id) then
    raise exception 'Aucun résultat à valider.';
  end if;
  if v_m.participants_definis and exists(
    select 1 from public.participants_manche p where p.manche_id=p_manche_id
      and not exists(select 1 from public.resultats r where r.manche_id=p_manche_id
        and r.athlete_id is not distinct from p.athlete_id
        and r.equipe_id is not distinct from p.equipe_id)
  ) then raise exception 'Chaque participant doit posséder un résultat avant validation.'; end if;
  if exists(select 1 from(
    select position,points,temps_total_millisecondes,row_number() over(order by position,id) rang
    from public.resultats where manche_id=p_manche_id and statut='arrive'
  ) r where position is distinct from rang or points<>greatest(6-rang,0)
    or temps_total_millisecondes is null or temps_total_millisecondes not between 0 and 604800000)
  then raise exception 'Les places, temps et points doivent être corrigés avant validation.'; end if;
  update public.manches set revision_validation_resultats=p_revision,date_modification=now()
    where id=p_manche_id;
end $$;
revoke all on function public.valider_resultats_manche(uuid,bigint) from public,anon;
grant execute on function public.valider_resultats_manche(uuid,bigint) to authenticated;

-- Une équipe déjà affectée à une manche ou classée ne peut pas être supprimée.
create or replace function public.supprimer_equipe(p_equipe_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare
  v_competition public.competitions;
begin
  select c.* into v_competition
    from public.equipes e
    join public.competitions c on c.id=e.competition_id
    where e.id=p_equipe_id;
  if not found or not public.securite_coach_competition(v_competition.id) then
    raise exception 'Équipe introuvable.' using errcode='42501';
  end if;
  if v_competition.statut::text not in ('brouillon','ouverte') then
    raise exception
      'Les équipes ne se modifient plus une fois la compétition démarrée.'
      using errcode='22023';
  end if;
  if exists(select 1 from public.participants_manche where equipe_id=p_equipe_id)
    or exists(select 1 from public.resultats where equipe_id=p_equipe_id) then
    raise exception 'Cette équipe est affectée à une manche : retire-la d’abord des manches.'
      using errcode='22023';
  end if;
  delete from public.equipes where id=p_equipe_id;
end $$;
revoke all on function public.supprimer_equipe(uuid) from public,anon;
grant execute on function public.supprimer_equipe(uuid) to authenticated;

commit;
