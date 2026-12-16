-- Annuler la dernière arrivée d'une manche en cours (mauvais participant
-- touché). L'heure est renvoyée pour être attribuée au bon participant.
-- Seule la dernière place peut être annulée : les autres places restent
-- justes. En relais, le dernier passage de l'équipe est aussi annulé pour
-- que son dernier relayeur puisse être resaisi.
begin;

create or replace function public.annuler_derniere_arrivee(
  p_manche_id uuid, p_resultat_id uuid
) returns timestamptz language plpgsql security definer set search_path='' as $$
declare v_m public.manches; v_r public.resultats; v_mode text;
begin
  select * into v_m from public.manches where id=p_manche_id for update;
  if not found or not public.saisie_resultats_epreuve_autorisee(v_m.epreuve_id) then
    raise exception 'Tu ne peux pas modifier cette manche.' using errcode='42501';
  end if;
  if v_m.statut<>'en_cours' or v_m.resultats_publies then
    raise exception 'Une arrivée ne s’annule que pendant la manche.';
  end if;
  select * into v_r from public.resultats
    where id=p_resultat_id and manche_id=p_manche_id and statut='arrive';
  if not found then
    raise exception 'Arrivée introuvable. Actualise la manche.';
  end if;
  if exists(select 1 from public.resultats where manche_id=p_manche_id
    and statut='arrive' and position>v_r.position) then
    raise exception 'Seule la dernière arrivée peut être annulée.';
  end if;

  delete from public.resultats where id=v_r.id;

  if v_r.equipe_id is not null and to_regclass('public.passages_relais') is not null then
    execute 'delete from public.passages_relais where id=(
      select id from public.passages_relais where manche_id=$1 and equipe_id=$2
      order by numero_relais desc limit 1)' using p_manche_id, v_r.equipe_id;
  end if;

  -- Plus aucune arrivée : le délai qui partait de la première arrivée est
  -- remis à zéro (en contre la montre, il part du départ et ne change pas).
  if not exists(select 1 from public.resultats where manche_id=p_manche_id and statut='arrive') then
    select to_jsonb(e)->>'mode_chrono' into v_mode from public.epreuves e where e.id=v_m.epreuve_id;
    if coalesce(v_mode,'delai_apres_premier')<>'contre_la_montre' then
      update public.manches set heure_premiere_arrivee=null,heure_fin_delai=null,
        date_modification=now() where id=p_manche_id;
    end if;
  end if;
  return v_r.heure_arrivee;
end $$;

revoke all on function public.annuler_derniere_arrivee(uuid,uuid) from public,anon;
grant execute on function public.annuler_derniere_arrivee(uuid,uuid) to authenticated;

commit;
