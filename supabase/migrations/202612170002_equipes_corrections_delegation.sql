-- Mode équipe, compléments :
-- * corrections manuelles des résultats d'équipe (saisie, statut, place,
--   temps, pénalité ou bonus) avec la même logique que pour les athlètes ;
-- * saisie déléguée : un coach autorisé sur une épreuve par équipes liste
--   les équipes de la manche et leurs membres (noms des relayeurs).
begin;

-- Corps commun aux athlètes et aux équipes. Identique à
-- editer_resultat_manche (202611020005), sauf l'identification du
-- participant (athlète ou équipe) et la réponse, qui inclut les équipes.
create or replace function public.editer_resultat_participant(
  p_manche_id uuid, p_athlete_id uuid, p_equipe_id uuid, p_resultat_id uuid, p_revision bigint,
  p_statut text, p_mode text, p_position integer, p_temps_ms bigint,
  p_commentaire text, p_accepter_depublication boolean
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_m public.manches; v_cible public.resultats; v_id uuid; v_competition uuid;
  v_avant uuid[]; v_liste uuid[]; v_ancien integer; v_index integer;
  v_leader bigint; v_reponse jsonb; v_revision bigint; v_arrivee timestamptz;
begin
  v_m:=public.verifier_edition_resultats(p_manche_id,p_revision);
  if num_nonnulls(p_athlete_id,p_equipe_id)<>1 then
    raise exception 'Indique un athlète ou une équipe.' using errcode='22023';
  end if;
  if p_statut is null or p_statut not in ('arrive','hors_delai','abandon','disqualifie')
    or p_mode is null or p_mode not in ('decaler','echanger','temps')
    or length(coalesce(p_commentaire,''))>1000 then
    raise exception 'Statut, mode ou commentaire invalide.' using errcode='22023';
  end if;
  if v_m.resultats_publies and p_accepter_depublication is distinct from true then
    raise exception 'Confirme le retrait de publication de toute la manche.';
  end if;
  perform 1 from public.resultats where manche_id=p_manche_id for update;
  if p_resultat_id is not null then
    select * into v_cible from public.resultats
      where id=p_resultat_id and manche_id=p_manche_id
        and athlete_id is not distinct from p_athlete_id
        and equipe_id is not distinct from p_equipe_id;
    if not found then raise exception 'Résultat introuvable. Actualise le classement.'; end if;
    v_id:=v_cible.id;
  else
    select competition_id into v_competition from public.epreuves where id=v_m.epreuve_id;
    if p_athlete_id is not null and not exists(select 1 from public.inscriptions where competition_id=v_competition and athlete_id=p_athlete_id) then
      raise exception 'Cet athlète n’est pas inscrit à cette compétition.';
    end if;
    if p_equipe_id is not null and not exists(select 1 from public.equipes where id=p_equipe_id and competition_id=v_competition) then
      raise exception 'Cette équipe n’appartient pas à cette compétition.';
    end if;
    if exists(select 1 from public.resultats where manche_id=p_manche_id
      and athlete_id is not distinct from p_athlete_id and equipe_id is not distinct from p_equipe_id) then
      raise exception 'Un résultat existe déjà pour ce participant. Actualise le classement.';
    end if;
    v_id:=gen_random_uuid();
  end if;
  select coalesce(array_agg(id order by position nulls last,id),'{}'::uuid[])
    into v_avant from public.resultats where manche_id=p_manche_id and statut='arrive';
  v_ancien:=array_position(v_avant,v_id);
  if p_statut='arrive' then
    if p_temps_ms is null or p_temps_ms<0 or p_temps_ms>604800000 then
      raise exception 'Saisis un temps compris entre zéro et sept jours.' using errcode='22023';
    end if;
    v_arrivee:=v_m.heure_depart+p_temps_ms*interval '1 millisecond';
    if v_m.heure_fin_delai is not null and v_arrivee>=v_m.heure_fin_delai then
      raise exception 'Ce temps atteint le délai limite. Utilise le statut Hors délai.';
    end if;
    v_index:=cardinality(v_avant)+case when v_ancien is null then 1 else 0 end;
    if p_mode<>'temps' and (p_position is null or p_position<1 or p_position>v_index) then
      raise exception 'La position doit être comprise entre 1 et %.',v_index using errcode='22023';
    end if;
    if p_mode='echanger' and v_ancien is null then
      raise exception 'L’échange nécessite un athlète déjà classé.';
    end if;
  elsif p_temps_ms is not null or p_position is not null then
    raise exception 'Un statut sans arrivée ne possède ni place ni temps.' using errcode='22023';
  end if;
  -- Le retrait est atomique avec le classement ; aucun état intermédiaire public.
  update public.manches set resultats_publies=false where id=p_manche_id;
  set constraints public.resultats_manche_position_unique deferred;
  if p_resultat_id is null then
    insert into public.resultats(id,manche_id,athlete_id,equipe_id,position,points,statut,
      heure_arrivee,temps_total_millisecondes,ecart_premier_millisecondes,commentaire)
    select v_id,p_manche_id,p_athlete_id,p_equipe_id,
      case when p_statut='arrive' then coalesce(p_position,cardinality(v_avant)+1) end,0,x.statut,
      v_arrivee,case when p_statut='arrive' then p_temps_ms end,
      case when p_statut='arrive' then 0 end,nullif(btrim(p_commentaire),'')
      from jsonb_populate_record(null::public.resultats,jsonb_build_object('statut',p_statut)) x;
  else
    update public.resultats r set
      statut=x.statut,
      position=case when p_statut='arrive' then coalesce(p_position,r.position,cardinality(v_avant)+1) end,
      points=0,heure_arrivee=v_arrivee,
      temps_total_millisecondes=case when p_statut='arrive' then p_temps_ms end,
      ecart_premier_millisecondes=case when p_statut='arrive' then 0 end,
      commentaire=nullif(btrim(p_commentaire),''),date_modification=now()
      from jsonb_populate_record(null::public.resultats,jsonb_build_object('statut',p_statut)) x
      where r.id=v_id;
  end if;
  if p_statut='arrive' and p_mode='temps' then
    select coalesce(array_agg(id order by temps_total_millisecondes,position nulls last,id),'{}'::uuid[])
      into v_liste from public.resultats where manche_id=p_manche_id and statut='arrive';
  elsif p_statut='arrive' and p_mode='echanger' then
    v_liste:=v_avant; v_liste[v_ancien]:=v_avant[p_position]; v_liste[p_position]:=v_id;
  else
    select coalesce(array_agg(id order by position nulls last,id),'{}'::uuid[])
      into v_liste from public.resultats where manche_id=p_manche_id and statut='arrive' and id<>v_id;
    if p_statut='arrive' then
      v_liste:=coalesce(v_liste[1:p_position-1],'{}'::uuid[]) ||
        array[v_id] || coalesce(v_liste[p_position:cardinality(v_liste)],'{}'::uuid[]);
    end if;
  end if;
  if cardinality(v_liste)>0 then
    select temps_total_millisecondes into v_leader from public.resultats where id=v_liste[1];
    for v_index in 1..cardinality(v_liste) loop
      update public.resultats set position=v_index,points=greatest(6-v_index,0),
        ecart_premier_millisecondes=temps_total_millisecondes-v_leader,
        date_publication=null,date_modification=now()
        where id=v_liste[v_index];
    end loop;
  end if;
  update public.resultats set position=null,points=0,heure_arrivee=null,
    temps_total_millisecondes=null,ecart_premier_millisecondes=null,
    date_publication=null,date_modification=now()
    where manche_id=p_manche_id and statut<>'arrive';
  update public.resultats set date_publication=null where manche_id=p_manche_id and date_publication is not null;
  set constraints public.resultats_manche_position_unique immediate;
  select revision_resultats into v_revision from public.manches where id=p_manche_id;
  select coalesce(jsonb_agg(to_jsonb(r)||case when r.equipe_id is not null
      then jsonb_build_object('equipes',jsonb_build_object('id',q.id,'nom',q.nom))
      else jsonb_build_object('profils',
        jsonb_build_object('id',p.id,'prenom',p.prenom,'nom',p.nom)) end
    order by r.position nulls last,r.id),'[]'::jsonb)
    into v_reponse from public.resultats r
    left join public.profils p on p.id=r.athlete_id
    left join public.equipes q on q.id=r.equipe_id
    where r.manche_id=p_manche_id;
  return jsonb_build_object('resultats',v_reponse,'revision',v_revision,'depublies',v_m.resultats_publies);
end $$;
revoke all on function public.editer_resultat_participant(
  uuid,uuid,uuid,uuid,bigint,text,text,integer,bigint,text,boolean) from public,anon,authenticated;

-- Signature existante, utilisée par les versions installées de l'application.
create or replace function public.editer_resultat_manche(
  p_manche_id uuid, p_athlete_id uuid, p_resultat_id uuid, p_revision bigint,
  p_statut text, p_mode text, p_position integer, p_temps_ms bigint,
  p_commentaire text, p_accepter_depublication boolean
) returns jsonb language sql security definer set search_path='' as $$
  select public.editer_resultat_participant(p_manche_id,p_athlete_id,null,p_resultat_id,
    p_revision,p_statut,p_mode,p_position,p_temps_ms,p_commentaire,p_accepter_depublication);
$$;

create or replace function public.editer_resultat_equipe_manche(
  p_manche_id uuid, p_equipe_id uuid, p_resultat_id uuid, p_revision bigint,
  p_statut text, p_mode text, p_position integer, p_temps_ms bigint,
  p_commentaire text, p_accepter_depublication boolean
) returns jsonb language sql security definer set search_path='' as $$
  select public.editer_resultat_participant(p_manche_id,null,p_equipe_id,p_resultat_id,
    p_revision,p_statut,p_mode,p_position,p_temps_ms,p_commentaire,p_accepter_depublication);
$$;

revoke all on function public.editer_resultat_manche(uuid,uuid,uuid,bigint,text,text,integer,bigint,text,boolean) from public,anon;
grant execute on function public.editer_resultat_manche(uuid,uuid,uuid,bigint,text,text,integer,bigint,text,boolean) to authenticated;
revoke all on function public.editer_resultat_equipe_manche(uuid,uuid,uuid,bigint,text,text,integer,bigint,text,boolean) from public,anon;
grant execute on function public.editer_resultat_equipe_manche(uuid,uuid,uuid,bigint,text,text,integer,bigint,text,boolean) to authenticated;

-- ------------------------------------------------------ saisie déléguée
-- Équipes d'une manche et leurs membres, pour le coach responsable ou un
-- coach autorisé sur l'épreuve.
create or replace function public.lister_equipes_manche_delegue(p_manche_id uuid)
returns setof jsonb language plpgsql stable security definer set search_path='' as $$
declare v_epreuve uuid;
begin
  select m.epreuve_id into v_epreuve from public.manches m where m.id=p_manche_id;
  if not found or not public.saisie_resultats_epreuve_autorisee(v_epreuve) then
    raise exception 'Tu ne peux pas consulter les équipes de cette manche.' using errcode='42501';
  end if;
  return query
    select jsonb_build_object(
      'id',q.id,'competition_id',q.competition_id,'nom',q.nom,
      'membres',coalesce((
        select jsonb_agg(jsonb_build_object('id',p.id,'pseudo',p.pseudo) order by p.pseudo,p.id)
        from public.equipe_membres em join public.profils p on p.id=em.athlete_id
        where em.equipe_id=q.id),'[]'::jsonb)
    )
    from public.participants_manche pm
    join public.equipes q on q.id=pm.equipe_id
    where pm.manche_id=p_manche_id
    order by pm.ordre_depart,q.nom,q.id;
end $$;
revoke all on function public.lister_equipes_manche_delegue(uuid) from public,anon;
grant execute on function public.lister_equipes_manche_delegue(uuid) to authenticated;

commit;
