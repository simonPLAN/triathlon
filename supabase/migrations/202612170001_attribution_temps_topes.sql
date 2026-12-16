-- Saisie rapide des arrivées : le coach « tope » chaque passage sur la ligne
-- (l'heure est prise à ce moment), puis attribue les temps aux participants.
-- Un temps topé avant la fin du délai peut être attribué jusqu'à 5 minutes
-- après celle-ci, tant que la manche n'est pas clôturée. Un temps postérieur
-- au délai reste refusé.
-- Seule la condition sur le délai change ; le reste des deux fonctions est
-- identique aux versions en production (202611130007 et 202612160002).
begin;

create or replace function public.enregistrer_arrivee_atomique(
  p_manche_id uuid,p_athlete_id uuid,p_heure_arrivee timestamptz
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
  if not exists(select 1 from public.participants_manche where manche_id=p_manche_id and athlete_id=p_athlete_id) then
    raise exception 'Cet athlète n’est pas affecté à cette manche.';
  end if;
  if p_heure_arrivee is null or p_heure_arrivee<v_m.heure_depart
    or p_heure_arrivee>clock_timestamp()+interval '2 minutes' then
    raise exception 'Horaire d’arrivée invalide. Vérifie l’horloge de l’appareil puis actualise.';
  end if;
  if v_m.heure_fin_delai is not null and
    (p_heure_arrivee>=v_m.heure_fin_delai
      or clock_timestamp()>=v_m.heure_fin_delai+interval '5 minutes') then
    raise exception 'Le délai est écoulé : aucune nouvelle arrivée.';
  end if;
  if exists(select 1 from public.resultats where manche_id=p_manche_id and athlete_id=p_athlete_id) then
    raise exception 'Un résultat existe déjà pour cet athlète.';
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
  insert into public.resultats(manche_id,athlete_id,position,points,heure_arrivee,
    temps_total_millisecondes,ecart_premier_millisecondes,statut)
    values(p_manche_id,p_athlete_id,v_position,greatest(6-v_position,0),p_heure_arrivee,
      round(extract(epoch from (p_heure_arrivee-v_m.heure_depart))*1000),
      round(extract(epoch from (p_heure_arrivee-v_premiere))*1000),'arrive')
    returning * into v_r;
  select to_jsonb(v_r)||jsonb_build_object('profils',
    jsonb_build_object('id',p.id,'pseudo',p.pseudo))
    into v_reponse from public.profils p where p.id=p_athlete_id;
  return v_reponse;
end $$;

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
    (p_heure_arrivee>=v_m.heure_fin_delai
      or clock_timestamp()>=v_m.heure_fin_delai+interval '5 minutes') then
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

revoke all on function public.enregistrer_arrivee_atomique(uuid,uuid,timestamptz) from public,anon;
grant execute on function public.enregistrer_arrivee_atomique(uuid,uuid,timestamptz) to authenticated;
revoke all on function public.enregistrer_arrivee_equipe_atomique(uuid,uuid,timestamptz) from public,anon;
grant execute on function public.enregistrer_arrivee_equipe_atomique(uuid,uuid,timestamptz) to authenticated;

commit;
