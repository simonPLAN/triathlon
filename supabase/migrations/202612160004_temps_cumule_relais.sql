-- Deux réglages d'épreuve :
-- * classement au temps cumulé : l'épreuve se classe au temps total de ses
--   manches au lieu des points (le calcul se fait dans l'application) ;
-- * relais : en compétition par équipes, chaque membre fait un relais à tour
--   de rôle ; l'équipe est arrivée quand son dernier relayeur passe la ligne.
-- Les épreuves existantes restent classées aux points, sans relais.
begin;

-- ---------------------------------------------------------------- schéma
alter table public.epreuves
  add column if not exists mode_classement text not null default 'points';
alter table public.epreuves
  add column if not exists relais boolean not null default false;

alter table public.epreuves drop constraint if exists epreuves_mode_classement_valide;
alter table public.epreuves add constraint epreuves_mode_classement_valide
  check (mode_classement in ('points','temps_cumule'));

-- Un passage par relayeur et par manche. La clé vers les membres d'équipe
-- suit la suppression de compte (inscription → membre → passages).
create table if not exists public.passages_relais (
  id uuid primary key default gen_random_uuid(),
  manche_id uuid not null references public.manches(id) on delete cascade,
  equipe_id uuid not null,
  athlete_id uuid not null,
  numero_relais integer not null check (numero_relais between 1 and 20),
  heure_passage timestamptz not null,
  date_creation timestamptz not null default now(),
  constraint passages_relais_membre_fkey foreign key (equipe_id,athlete_id)
    references public.equipe_membres(equipe_id,athlete_id) on delete cascade,
  constraint passages_relais_un_par_relayeur unique (manche_id,athlete_id),
  constraint passages_relais_ordre_unique unique (manche_id,equipe_id,numero_relais)
);
create index if not exists passages_relais_equipe_idx
  on public.passages_relais(equipe_id,athlete_id);

alter table public.passages_relais enable row level security;
drop policy if exists passages_relais_lecture on public.passages_relais;
create policy passages_relais_lecture on public.passages_relais
  for select to authenticated using (public.securite_resultat_visible(manche_id));
revoke all on public.passages_relais from public,anon,authenticated;
grant select on public.passages_relais to authenticated;

-- ------------------------------------------------- configuration d'épreuve
create or replace function public.enregistrer_epreuve_configuree(
  p_id uuid, p_competition_id uuid, p_nom text, p_discipline text,
  p_distance_metres integer, p_nombre_manches integer,
  p_ordre integer, p_duree_limite_secondes integer,
  p_mode_chrono text, p_temps_manches_secondes integer[],
  p_elimination_hors_temps boolean,
  p_mode_classement text, p_relais boolean
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_epreuve public.epreuves; v_resultat jsonb;
begin
  if p_mode_classement is null or p_mode_classement not in ('points','temps_cumule')
    or p_relais is null then
    raise exception 'Les informations de l’épreuve sont invalides.';
  end if;
  if p_relais and not exists(
    select 1 from public.competitions c
    where c.id=p_competition_id and c.mode_competition='equipe'
  ) then
    raise exception 'Le relais est réservé aux compétitions par équipes.';
  end if;
  v_resultat := public.enregistrer_epreuve_configuree(
    p_id,p_competition_id,p_nom,p_discipline,p_distance_metres,p_nombre_manches,
    p_ordre,p_duree_limite_secondes,p_mode_chrono,p_temps_manches_secondes,
    p_elimination_hors_temps);
  update public.epreuves set mode_classement=p_mode_classement, relais=p_relais
    where id=(v_resultat->>'id')::uuid
    returning * into v_epreuve;
  return to_jsonb(v_epreuve);
end $$;

revoke all on function public.enregistrer_epreuve_configuree(
  uuid,uuid,text,text,integer,integer,integer,integer,text,integer[],boolean,text,boolean)
  from public, anon;
grant execute on function public.enregistrer_epreuve_configuree(
  uuid,uuid,text,text,integer,integer,integer,integer,text,integer[],boolean,text,boolean)
  to authenticated;

-- ------------------------------------------------------------------ relais
-- Le coach touche le relayeur qui termine son relais ; l'ordre se construit
-- au fil de la saisie. Au dernier relayeur, l'arrivée de l'équipe est
-- enregistrée dans la même transaction.
create or replace function public.enregistrer_passage_relais(
  p_manche_id uuid, p_athlete_id uuid, p_heure_passage timestamptz
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_m public.manches;
  v_relais boolean;
  v_equipe uuid;
  v_dernier timestamptz;
  v_numero integer;
  v_membres integer;
  v_passage public.passages_relais;
  v_resultat jsonb;
begin
  select * into v_m from public.manches where id=p_manche_id for update;
  if not found or not public.saisie_resultats_epreuve_autorisee(v_m.epreuve_id) then
    raise exception 'Tu ne peux pas saisir ce passage.' using errcode='42501';
  end if;
  select e.relais into v_relais from public.epreuves e where e.id=v_m.epreuve_id;
  if not coalesce(v_relais,false) then
    raise exception 'Cette épreuve n’est pas un relais.';
  end if;
  if v_m.statut<>'en_cours' or v_m.heure_depart is null or v_m.resultats_publies then
    raise exception 'La manche doit être en cours.';
  end if;
  select pm.equipe_id into v_equipe
    from public.participants_manche pm
    join public.equipe_membres em on em.equipe_id=pm.equipe_id
    where pm.manche_id=p_manche_id and em.athlete_id=p_athlete_id;
  if v_equipe is null then
    raise exception 'Ce relayeur n’appartient à aucune équipe de la manche.';
  end if;
  if exists(select 1 from public.resultats where manche_id=p_manche_id and equipe_id=v_equipe) then
    raise exception 'Cette équipe a déjà un résultat.';
  end if;
  if exists(select 1 from public.passages_relais
    where manche_id=p_manche_id and athlete_id=p_athlete_id) then
    raise exception 'Ce relayeur a déjà terminé son relais.';
  end if;
  select max(heure_passage), count(*)+1 into v_dernier, v_numero
    from public.passages_relais where manche_id=p_manche_id and equipe_id=v_equipe;
  if p_heure_passage is null
    or p_heure_passage<greatest(v_m.heure_depart,coalesce(v_dernier,v_m.heure_depart))
    or p_heure_passage>clock_timestamp()+interval '2 minutes' then
    raise exception 'Horaire de passage invalide. Vérifie l’horloge de l’appareil puis actualise.';
  end if;
  if v_m.heure_fin_delai is not null and
    (p_heure_passage>=v_m.heure_fin_delai or clock_timestamp()>=v_m.heure_fin_delai) then
    raise exception 'Le délai est écoulé : aucun nouveau passage.';
  end if;

  insert into public.passages_relais(manche_id,equipe_id,athlete_id,numero_relais,heure_passage)
    values(p_manche_id,v_equipe,p_athlete_id,v_numero,p_heure_passage)
    returning * into v_passage;

  select count(*) into v_membres from public.equipe_membres where equipe_id=v_equipe;
  if v_numero>=v_membres then
    v_resultat := public.enregistrer_arrivee_equipe_atomique(
      p_manche_id,v_equipe,p_heure_passage);
  end if;
  return jsonb_build_object(
    'passage',to_jsonb(v_passage),
    'nombre_relayeurs',v_membres,
    'equipe_terminee',v_resultat is not null,
    'resultat',v_resultat);
end $$;

-- Annule le dernier passage d'une équipe encore en course (erreur de saisie).
create or replace function public.annuler_passage_relais(
  p_manche_id uuid, p_athlete_id uuid
) returns void language plpgsql security definer set search_path='' as $$
declare v_m public.manches; v_passage public.passages_relais;
begin
  select * into v_m from public.manches where id=p_manche_id for update;
  if not found or not public.saisie_resultats_epreuve_autorisee(v_m.epreuve_id) then
    raise exception 'Tu ne peux pas modifier ce passage.' using errcode='42501';
  end if;
  if v_m.statut<>'en_cours' or v_m.resultats_publies then
    raise exception 'La manche doit être en cours.';
  end if;
  select * into v_passage from public.passages_relais
    where manche_id=p_manche_id and athlete_id=p_athlete_id;
  if not found then
    raise exception 'Aucun passage à annuler pour ce relayeur.';
  end if;
  if exists(select 1 from public.resultats
    where manche_id=p_manche_id and equipe_id=v_passage.equipe_id) then
    raise exception 'L’équipe est arrivée : corrige son résultat après la fin de la manche.';
  end if;
  if exists(select 1 from public.passages_relais
    where manche_id=p_manche_id and equipe_id=v_passage.equipe_id
      and numero_relais>v_passage.numero_relais) then
    raise exception 'Seul le dernier passage de l’équipe peut être annulé.';
  end if;
  delete from public.passages_relais where id=v_passage.id;
end $$;

revoke all on function public.enregistrer_passage_relais(uuid,uuid,timestamptz) from public,anon;
grant execute on function public.enregistrer_passage_relais(uuid,uuid,timestamptz) to authenticated;
revoke all on function public.annuler_passage_relais(uuid,uuid) from public,anon;
grant execute on function public.annuler_passage_relais(uuid,uuid) to authenticated;

commit;
