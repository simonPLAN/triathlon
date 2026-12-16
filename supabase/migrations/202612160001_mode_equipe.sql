-- Mode de compétition et équipes nommées.
-- Une compétition est « classique » (comportement historique) ou « equipe ».
-- Une équipe appartient à une compétition ; ses membres sont des athlètes déjà
-- inscrits à cette compétition, et un athlète ne peut être que dans une équipe
-- par compétition. Le coach propriétaire gère les équipes via des fonctions.
begin;

alter table public.competitions
  add column if not exists mode_competition text not null default 'classique',
  add column if not exists taille_equipe_max smallint;

alter table public.competitions
  drop constraint if exists competitions_mode_check,
  drop constraint if exists competitions_taille_equipe_check;
alter table public.competitions
  add constraint competitions_mode_check
    check (mode_competition in ('classique','equipe')),
  add constraint competitions_taille_equipe_check
    check (
      taille_equipe_max is null
      or (mode_competition='equipe' and taille_equipe_max between 2 and 20)
    );

create table if not exists public.equipes (
  id uuid primary key default gen_random_uuid(),
  competition_id uuid not null
    references public.competitions(id) on delete cascade,
  nom text not null,
  date_creation timestamptz not null default now(),
  date_modification timestamptz not null default now(),
  constraint equipes_nom_check check (length(btrim(nom)) between 2 and 60),
  constraint equipes_id_competition_unique unique (id,competition_id)
);

create unique index if not exists equipes_competition_nom_unique
  on public.equipes(competition_id,lower(btrim(nom)));

create table if not exists public.equipe_membres (
  equipe_id uuid not null,
  competition_id uuid not null,
  athlete_id uuid not null,
  date_ajout timestamptz not null default now(),
  primary key (equipe_id,athlete_id),
  constraint equipe_membres_un_seul_par_competition
    unique (competition_id,athlete_id),
  constraint equipe_membres_equipe_fkey
    foreign key (equipe_id,competition_id)
    references public.equipes(id,competition_id) on delete cascade,
  constraint equipe_membres_inscription_fkey
    foreign key (competition_id,athlete_id)
    references public.inscriptions(competition_id,athlete_id) on delete cascade
);

alter table public.equipes enable row level security;
alter table public.equipe_membres enable row level security;

revoke all on public.equipes from anon,authenticated;
revoke all on public.equipe_membres from anon,authenticated;
grant select on public.equipes to authenticated;
grant select on public.equipe_membres to authenticated;

drop policy if exists "Coach lit les equipes de sa competition" on public.equipes;
create policy "Coach lit les equipes de sa competition" on public.equipes
for select to authenticated using (
  public.securite_coach_competition(competition_id)
);

drop policy if exists "Coach lit les membres des equipes de sa competition"
  on public.equipe_membres;
create policy "Coach lit les membres des equipes de sa competition"
on public.equipe_membres
for select to authenticated using (
  public.securite_coach_competition(competition_id)
);

-- Le mode et la taille maximale ne peuvent pas contredire les équipes créées.
create or replace function public.proteger_mode_competition()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if new.mode_competition is distinct from old.mode_competition then
    if old.statut::text <> 'brouillon' then
      raise exception
        'Le mode ne peut être modifié que sur une compétition en brouillon.'
        using errcode='22023';
    end if;
    if old.mode_competition='equipe'
      and exists(select 1 from public.equipes where competition_id=old.id) then
      raise exception 'Supprime d’abord les équipes pour changer de mode.'
        using errcode='22023';
    end if;
  end if;
  if new.taille_equipe_max is not null
    and new.taille_equipe_max is distinct from old.taille_equipe_max
    and exists(
      select 1 from public.equipe_membres m
      where m.competition_id=old.id
      group by m.equipe_id
      having count(*) > new.taille_equipe_max
    ) then
    raise exception
      'Une équipe existante dépasse déjà cette taille maximale.'
      using errcode='22023';
  end if;
  return new;
end $$;
revoke all on function public.proteger_mode_competition()
  from public,anon,authenticated;

drop trigger if exists proteger_mode_competition on public.competitions;
create trigger proteger_mode_competition
  before update of mode_competition,taille_equipe_max on public.competitions
  for each row execute function public.proteger_mode_competition();

create or replace function public.enregistrer_equipe(
  p_competition_id uuid,
  p_equipe_id uuid,
  p_nom text,
  p_athlete_ids uuid[]
) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  v_competition public.competitions;
  v_equipe public.equipes;
  v_nom text := btrim(p_nom);
begin
  if not public.securite_coach_competition(p_competition_id) then
    raise exception 'Compétition introuvable.' using errcode='42501';
  end if;
  select * into v_competition from public.competitions
    where id=p_competition_id for update;
  if v_competition.mode_competition <> 'equipe' then
    raise exception 'Cette compétition n’est pas en mode équipe.'
      using errcode='22023';
  end if;
  if v_competition.statut::text not in ('brouillon','ouverte') then
    raise exception
      'Les équipes ne se modifient plus une fois la compétition démarrée.'
      using errcode='22023';
  end if;
  if length(v_nom) not between 2 and 60 then
    raise exception 'Le nom de l’équipe doit contenir entre 2 et 60 caractères.'
      using errcode='22023';
  end if;
  if coalesce(cardinality(p_athlete_ids),0)=0
    or cardinality(p_athlete_ids) <> (
      select count(distinct u.athlete_id)
      from unnest(p_athlete_ids) as u(athlete_id)
    ) then
    raise exception 'La liste des athlètes est vide ou contient des doublons.'
      using errcode='22023';
  end if;
  if v_competition.taille_equipe_max is not null
    and cardinality(p_athlete_ids) > v_competition.taille_equipe_max then
    raise exception 'Une équipe ne peut pas dépasser % athlètes.',
      v_competition.taille_equipe_max using errcode='22023';
  end if;
  if exists(
    select 1 from unnest(p_athlete_ids) as u(athlete_id)
    where not exists(
      select 1 from public.inscriptions i
      where i.competition_id=p_competition_id and i.athlete_id=u.athlete_id
    )
  ) then
    raise exception 'Chaque membre doit être inscrit à la compétition.'
      using errcode='42501';
  end if;
  if exists(
    select 1 from public.equipe_membres m
    where m.competition_id=p_competition_id
      and m.athlete_id = any(p_athlete_ids)
      and m.equipe_id is distinct from p_equipe_id
  ) then
    raise exception 'Un athlète appartient déjà à une autre équipe.'
      using errcode='22023';
  end if;

  if p_equipe_id is null then
    insert into public.equipes(competition_id,nom)
      values(p_competition_id,v_nom) returning * into v_equipe;
  else
    update public.equipes set nom=v_nom,date_modification=now()
      where id=p_equipe_id and competition_id=p_competition_id
      returning * into v_equipe;
    if not found then
      raise exception 'Équipe introuvable.' using errcode='42501';
    end if;
  end if;

  delete from public.equipe_membres where equipe_id=v_equipe.id;
  insert into public.equipe_membres(equipe_id,competition_id,athlete_id)
    select v_equipe.id,p_competition_id,u.athlete_id
    from unnest(p_athlete_ids) as u(athlete_id);

  return jsonb_build_object(
    'id',v_equipe.id,
    'competition_id',v_equipe.competition_id,
    'nom',v_equipe.nom,
    'athlete_ids',to_jsonb(p_athlete_ids)
  );
end $$;
revoke all on function public.enregistrer_equipe(uuid,uuid,text,uuid[])
  from public,anon;
grant execute on function public.enregistrer_equipe(uuid,uuid,text,uuid[])
  to authenticated;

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
  delete from public.equipes where id=p_equipe_id;
end $$;
revoke all on function public.supprimer_equipe(uuid) from public,anon;
grant execute on function public.supprimer_equipe(uuid) to authenticated;

-- La suppression de compte refuse toute clé étrangère inconnue vers les
-- profils ou les inscriptions : on déclare la cascade des membres d'équipe.
create or replace function public.verifier_schema_suppression_compte()
returns void language plpgsql security definer set search_path='' as $$
declare fk record;
begin
  for fk in
    select c.conrelid,c.confrelid,c.confdeltype,
      array(select a.attname::text from unnest(c.conkey) with ordinality k(num,ordre)
        join pg_catalog.pg_attribute a on a.attrelid=c.conrelid and a.attnum=k.num
        order by k.ordre) colonnes
    from pg_catalog.pg_constraint c
    join pg_catalog.pg_class t on t.oid=c.conrelid
    join pg_catalog.pg_namespace n on n.oid=t.relnamespace
    where c.contype='f' and n.nspname not in ('auth','storage')
      and c.confrelid in ('auth.users'::regclass,'public.profils'::regclass,
        'public.inscriptions'::regclass,'public.resultats'::regclass)
  loop
    if not (
      (fk.conrelid='public.profils'::regclass and fk.confrelid='auth.users'::regclass and fk.colonnes=array['compte_id'])
      or (fk.conrelid='public.competitions'::regclass and fk.confrelid='public.profils'::regclass and fk.colonnes=array['coach_id'])
      or (fk.conrelid='public.inscriptions'::regclass and fk.confrelid='public.profils'::regclass and fk.colonnes=array['athlete_id'])
      or (fk.conrelid='public.resultats'::regclass and fk.confrelid='public.profils'::regclass and fk.colonnes=array['athlete_id'])
      or (fk.conrelid='public.participants_manche'::regclass and fk.confrelid='public.profils'::regclass and fk.colonnes=array['athlete_id'] and fk.confdeltype='c')
      or (fk.conrelid='public.categories_athletes'::regclass and fk.confrelid='public.profils'::regclass and fk.colonnes=array['athlete_id'] and fk.confdeltype='c')
      or (fk.conrelid='public.groupes_athletes'::regclass and fk.confrelid='public.profils'::regclass and fk.colonnes=array['coach_id'] and fk.confdeltype='c')
      or (fk.conrelid='public.groupe_athletes_membres'::regclass and fk.confrelid='public.profils'::regclass and fk.colonnes=array['athlete_id'] and fk.confdeltype='c')
      or (fk.conrelid='public.affiches_epreuve'::regclass and fk.confrelid='public.profils'::regclass
        and fk.colonnes=array['cree_par'] and fk.confdeltype='n')
      or (fk.conrelid='public.equipe_membres'::regclass and fk.confrelid='public.inscriptions'::regclass
        and fk.colonnes=array['competition_id','athlete_id'] and fk.confdeltype='c')
    ) then raise exception 'Relation non prise en charge : suppression suspendue pour audit.'; end if;
  end loop;
  if not exists(select 1 from pg_catalog.pg_trigger where tgrelid='auth.users'::regclass
    and tgname='preparer_suppression_compte' and tgenabled in ('O','A')
    and tgfoid='public.preparer_suppression_compte()'::regprocedure) then
    raise exception 'Protection de suppression non installée.';
  end if;
end $$;
revoke all on function public.verifier_schema_suppression_compte()
  from public,anon,authenticated;
grant execute on function public.verifier_schema_suppression_compte() to service_role;

commit;
