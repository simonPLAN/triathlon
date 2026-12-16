    -- Contre la montre : chaque manche d'une épreuve a son propre temps limite,
    -- décompté dès le départ (ex. 2:00, 1:55, 1:50…), au lieu du délai qui
    -- démarre à la première arrivée. Option : élimination des participants hors
    -- temps pour les manches suivantes de l'épreuve.
    -- Les épreuves existantes restent en « délai après le premier » : rien ne change.
    begin;

    -- ---------------------------------------------------------------- schéma
    alter table public.epreuves
      add column if not exists mode_chrono text not null default 'delai_apres_premier';
    alter table public.epreuves
      add column if not exists temps_manches_secondes integer[];
    alter table public.epreuves
      add column if not exists elimination_hors_temps boolean not null default false;

    alter table public.epreuves drop constraint if exists epreuves_mode_chrono_valide;
    alter table public.epreuves add constraint epreuves_mode_chrono_valide
      check (mode_chrono in ('delai_apres_premier','contre_la_montre'));

    alter table public.epreuves drop constraint if exists epreuves_contre_la_montre_coherent;
    alter table public.epreuves add constraint epreuves_contre_la_montre_coherent
      check (
        (mode_chrono='delai_apres_premier' and not elimination_hors_temps)
        or (mode_chrono='contre_la_montre'
          and temps_manches_secondes is not null
          and cardinality(temps_manches_secondes)>=1
          and 0 < all(temps_manches_secondes)
          and 86400 >= all(temps_manches_secondes))
      );

    -- Temps prévu pour une manche : celui de la liste, ou le dernier de la liste.
    create or replace function public.temps_manche_contre_la_montre(
      p_epreuve public.epreuves, p_numero integer
    ) returns integer language sql immutable set search_path='' as $$
      select case
        when p_epreuve.mode_chrono<>'contre_la_montre'
          or p_epreuve.temps_manches_secondes is null
          or cardinality(p_epreuve.temps_manches_secondes)=0
          then p_epreuve.duree_limite_secondes
        else p_epreuve.temps_manches_secondes[
          least(greatest(p_numero,1),cardinality(p_epreuve.temps_manches_secondes))]
      end;
    $$;
    revoke all on function public.temps_manche_contre_la_montre(public.epreuves,integer)
      from public,anon,authenticated;

    -- ------------------------------------------------- configuration d'épreuve
    create or replace function public.enregistrer_epreuve_configuree(
      p_id uuid, p_competition_id uuid, p_nom text, p_discipline text,
      p_distance_metres integer, p_nombre_manches integer,
      p_ordre integer, p_duree_limite_secondes integer,
      p_mode_chrono text, p_temps_manches_secondes integer[],
      p_elimination_hors_temps boolean
    ) returns jsonb language plpgsql security definer set search_path = '' as $$
    declare v_epreuve public.epreuves; v_duree integer := p_duree_limite_secondes;
    begin
      perform public.verifier_configuration_competition(p_competition_id);
      if p_nom is null or length(btrim(p_nom)) not between 3 and 100
        or p_discipline is null or p_discipline not in ('natation', 'velo', 'course_a_pied')
        or p_distance_metres is null or p_distance_metres <= 0
        or p_nombre_manches is null or p_nombre_manches not between 1 and 1000
        or p_ordre is null or p_ordre <= 0
        or p_duree_limite_secondes is null or p_duree_limite_secondes <= 0
        or p_mode_chrono is null
        or p_mode_chrono not in ('delai_apres_premier','contre_la_montre')
        or p_elimination_hors_temps is null then
        raise exception 'Les informations de l’épreuve sont invalides.';
      end if;
      if p_mode_chrono='contre_la_montre' then
        if p_temps_manches_secondes is null
          or cardinality(p_temps_manches_secondes)<>p_nombre_manches
          or array_position(p_temps_manches_secondes,null) is not null
          or not (0 < all(p_temps_manches_secondes))
          or not (86400 >= all(p_temps_manches_secondes)) then
          raise exception 'Indique un temps valide (1 s à 24 h) pour chaque manche.';
        end if;
        -- Le délai de l'épreuve suit le temps de la première manche.
        v_duree := p_temps_manches_secondes[1];
      elsif p_elimination_hors_temps then
        raise exception 'L’élimination hors temps est réservée au contre la montre.';
      end if;

      if p_id is null then
        insert into public.epreuves (
          competition_id, nom, discipline, distance_metres, nombre_manches, ordre,
          duree_limite_secondes, mode_chrono, temps_manches_secondes, elimination_hors_temps
        ) select p_competition_id, btrim(p_nom), x.discipline,
          p_distance_metres, p_nombre_manches, p_ordre, v_duree, p_mode_chrono,
          case when p_mode_chrono='contre_la_montre' then p_temps_manches_secondes end,
          p_elimination_hors_temps
          from jsonb_populate_record(null::public.epreuves,
            jsonb_build_object('discipline', p_discipline)) x
          returning * into v_epreuve;
      else
        perform 1 from public.epreuves where id = p_id
          and competition_id = p_competition_id for update;
        if not found then raise exception 'Épreuve introuvable.'; end if;
        perform public.verifier_epreuve_sans_depart(p_id);
        update public.epreuves e set
          nom = btrim(p_nom),
          discipline = x.discipline,
          distance_metres = p_distance_metres, nombre_manches = p_nombre_manches,
          ordre = p_ordre, duree_limite_secondes = v_duree,
          mode_chrono = p_mode_chrono,
          temps_manches_secondes = case when p_mode_chrono='contre_la_montre'
            then p_temps_manches_secondes end,
          elimination_hors_temps = p_elimination_hors_temps,
          date_modification = now()
        from jsonb_populate_record(null::public.epreuves,
          jsonb_build_object('discipline', p_discipline)) x
        where e.id = p_id returning e.* into v_epreuve;
        -- Aucun résultat ne peut être perdu : le contrôle précédent refuse toute manche avec résultat.
        delete from public.manches where epreuve_id = p_id and numero > p_nombre_manches;
      end if;
      insert into public.manches (epreuve_id, numero, statut, resultats_publies)
        select v_epreuve.id, n, 'a_venir', false
        from generate_series(1, p_nombre_manches) n
        where not exists (
          select 1 from public.manches m where m.epreuve_id = v_epreuve.id and m.numero = n
        );

      -- Les manches à venir reçoivent leur temps : l'enchaînement automatique
      -- recopierait sinon le temps de la manche précédente.
      if v_epreuve.mode_chrono='contre_la_montre' then
        update public.manches m
          set duree_limite_secondes=public.temps_manche_contre_la_montre(v_epreuve,m.numero),
              date_modification=now()
          where m.epreuve_id=v_epreuve.id and m.statut='a_venir';
      else
        update public.manches m
          set duree_limite_secondes=null,date_modification=now()
          where m.epreuve_id=v_epreuve.id and m.statut='a_venir'
            and not m.participants_definis and m.duree_limite_secondes is not null;
      end if;
      return to_jsonb(v_epreuve);
    end $$;

    -- Ancienne signature, gardée pour les versions déjà installées de l'application :
    -- elle conserve le mode de chrono existant de l'épreuve.
    create or replace function public.enregistrer_epreuve_configuree(
      p_id uuid, p_competition_id uuid, p_nom text, p_discipline text,
      p_distance_metres integer, p_nombre_manches integer,
      p_ordre integer, p_duree_limite_secondes integer
    ) returns jsonb language plpgsql security definer set search_path = '' as $$
    declare v_existante public.epreuves;
    begin
      if p_id is not null then
        select * into v_existante from public.epreuves where id=p_id;
      end if;
      if v_existante.mode_chrono='contre_la_montre'
        and cardinality(v_existante.temps_manches_secondes)<>p_nombre_manches then
        raise exception 'Mets l’application à jour pour modifier une épreuve contre la montre.';
      end if;
      return public.enregistrer_epreuve_configuree(
        p_id,p_competition_id,p_nom,p_discipline,p_distance_metres,p_nombre_manches,
        p_ordre,p_duree_limite_secondes,
        coalesce(v_existante.mode_chrono,'delai_apres_premier'),
        v_existante.temps_manches_secondes,
        coalesce(v_existante.elimination_hors_temps,false));
    end $$;

    revoke all on function public.enregistrer_epreuve_configuree(
      uuid,uuid,text,text,integer,integer,integer,integer,text,integer[],boolean) from public, anon;
    grant execute on function public.enregistrer_epreuve_configuree(
      uuid,uuid,text,text,integer,integer,integer,integer,text,integer[],boolean) to authenticated;
    revoke all on function public.enregistrer_epreuve_configuree(
      uuid,uuid,text,text,integer,integer,integer,integer) from public, anon;
    grant execute on function public.enregistrer_epreuve_configuree(
      uuid,uuid,text,text,integer,integer,integer,integer) to authenticated;

    -- ---------------------------------------------------- délai dès le départ
    -- Au départ d'une manche contre la montre (par le coach ou par l'enchaînement
    -- automatique), la fin du délai est fixée. Elle ne bouge plus ensuite : les
    -- fonctions d'arrivée, qui fixent le délai à la première arrivée, ne peuvent
    -- donc pas la repousser.
    create or replace function public.fixer_delai_contre_la_montre()
    returns trigger language plpgsql security definer set search_path='' as $$
    declare v_epreuve public.epreuves;
    begin
      select * into v_epreuve from public.epreuves where id=new.epreuve_id;
      if not found or v_epreuve.mode_chrono<>'contre_la_montre' then
        return new;
      end if;
      if old.statut='a_venir' and new.statut='en_cours' then
        new.heure_depart := coalesce(new.heure_depart,clock_timestamp());
        new.heure_fin_delai := new.heure_depart + make_interval(secs=>coalesce(
          new.duree_limite_secondes,
          public.temps_manche_contre_la_montre(v_epreuve,new.numero)));
      elsif old.statut='en_cours' and old.heure_fin_delai is not null then
        new.heure_fin_delai := old.heure_fin_delai;
      end if;
      return new;
    end $$;
    revoke all on function public.fixer_delai_contre_la_montre() from public,anon,authenticated;

    drop trigger if exists fixer_delai_contre_la_montre on public.manches;
    create trigger fixer_delai_contre_la_montre before update on public.manches
      for each row execute function public.fixer_delai_contre_la_montre();

    -- ------------------------------------------------------------ élimination
    -- Un participant hors délai, ayant abandonné ou disqualifié dans une manche
    -- d'une épreuve avec élimination n'est plus affecté aux manches suivantes.
    -- La ligne est ignorée (et non refusée) pour que l'enchaînement automatique,
    -- qui recopie les participants de la manche précédente, continue sans eux.
    create or replace function public.participant_elimine_contre_la_montre(
      p_manche_id uuid, p_athlete_id uuid, p_equipe_id uuid
    ) returns boolean language sql stable security definer set search_path='' as $$
      select exists(
        select 1
        from public.manches m
        join public.epreuves e on e.id=m.epreuve_id
        join public.manches precedente
          on precedente.epreuve_id=m.epreuve_id and precedente.numero<m.numero
        join public.resultats r on r.manche_id=precedente.id
        where m.id=p_manche_id
          and e.mode_chrono='contre_la_montre'
          and e.elimination_hors_temps
          and r.statut in ('hors_delai','abandon','disqualifie')
          and r.athlete_id is not distinct from p_athlete_id
          and r.equipe_id is not distinct from p_equipe_id
      );
    $$;
    revoke all on function public.participant_elimine_contre_la_montre(uuid,uuid,uuid)
      from public,anon;
    grant execute on function public.participant_elimine_contre_la_montre(uuid,uuid,uuid)
      to authenticated;

    create or replace function public.ignorer_participant_elimine()
    returns trigger language plpgsql security definer set search_path='' as $$
    begin
      if public.participant_elimine_contre_la_montre(
          new.manche_id,new.athlete_id,new.equipe_id) then
        return null;
      end if;
      return new;
    end $$;
    revoke all on function public.ignorer_participant_elimine() from public,anon,authenticated;

    drop trigger if exists ignorer_participant_elimine on public.participants_manche;
    create trigger ignorer_participant_elimine before insert on public.participants_manche
      for each row execute function public.ignorer_participant_elimine();

    commit;
