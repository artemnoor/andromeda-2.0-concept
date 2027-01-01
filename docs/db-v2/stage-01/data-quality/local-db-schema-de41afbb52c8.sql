--
-- PostgreSQL database dump
--

-- Dumped from database version 17.4
-- Dumped by pg_dump version 17.4

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: btree_gist; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;


--
-- Name: EXTENSION btree_gist; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION btree_gist IS 'support for indexing common datatypes in GiST';


--
-- Name: academic_data_guard_active_release_state(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.academic_data_guard_active_release_state() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
        DECLARE
            target_release_id uuid;
        BEGIN
            IF TG_TABLE_NAME = 'active_data_release' THEN
                target_release_id := NEW.release_id;
                IF NOT EXISTS (
                    SELECT 1
                    FROM data_releases AS release
                    WHERE release.id = target_release_id
                      AND release.status = 'committed'
                      AND release.reconciliation_status IN ('passed', 'passed_with_gaps')
                ) THEN
                    RAISE EXCEPTION 'Active data release must be committed and reconciled'
                        USING ERRCODE = '23514',
                              CONSTRAINT = 'ck_active_data_release_reconciled';
                END IF;
            ELSIF TG_TABLE_NAME = 'data_releases' THEN
                IF EXISTS (
                    SELECT 1
                    FROM active_data_release AS active
                    WHERE active.release_id = OLD.id
                ) AND (
                    NEW.status IS DISTINCT FROM 'committed'
                    OR (
                        NEW.reconciliation_status IS DISTINCT FROM 'passed'
                        AND NEW.reconciliation_status IS DISTINCT FROM 'passed_with_gaps'
                    )
                ) THEN
                    RAISE EXCEPTION 'An active data release cannot become unreconciled'
                        USING ERRCODE = '23514',
                              CONSTRAINT = 'ck_active_data_release_reconciled';
                END IF;
            END IF;
            RETURN NEW;
        END
        $$;


--
-- Name: academic_data_guard_committed_fact(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.academic_data_guard_committed_fact() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
        DECLARE
            target_release_id uuid;
        BEGIN
            IF TG_OP = 'INSERT' THEN
                target_release_id := NEW.release_id;
            ELSIF TG_OP = 'DELETE' THEN
                target_release_id := OLD.release_id;
            ELSE
                target_release_id := OLD.release_id;
                IF NEW.release_id <> OLD.release_id THEN
                    RAISE EXCEPTION 'facts cannot move between data releases'
                        USING ERRCODE = '55000';
                END IF;
            END IF;

            IF EXISTS (
                SELECT 1 FROM data_releases
                WHERE id = target_release_id AND status = 'committed'
            ) THEN
                RAISE EXCEPTION 'committed release facts are append-only'
                    USING ERRCODE = '55000';
            END IF;

            IF TG_OP = 'DELETE' THEN
                RETURN OLD;
            END IF;
            RETURN NEW;
        END;
        $$;


--
-- Name: academic_data_reject_subject_classification_mutation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.academic_data_reject_subject_classification_mutation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
        BEGIN
            RAISE EXCEPTION 'Subject classification facts are append-only'
                USING ERRCODE = '55000';
        END
        $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: academic_data_alembic_version; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.academic_data_alembic_version (
    version_num character varying(32) NOT NULL
);


--
-- Name: achievement_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.achievement_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    achievement_policy_id uuid NOT NULL
);


--
-- Name: active_data_release; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_data_release (
    slot_key character varying(16) DEFAULT 'active'::character varying NOT NULL,
    release_id uuid NOT NULL,
    changed_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_active_data_release_only_active_slot CHECK (((slot_key)::text = 'active'::text))
);


--
-- Name: admission_campaigns; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_campaigns (
    university_id uuid NOT NULL,
    year integer NOT NULL,
    education_level character varying(80),
    campaign_kind character varying(80) NOT NULL,
    title text NOT NULL,
    date_note text,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_admission_campaigns_valid_year CHECK (((year >= 1900) AND (year <= 2200)))
);


--
-- Name: admission_document_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_document_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    document_id uuid NOT NULL
);


--
-- Name: admission_document_page_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_document_page_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    page_id uuid NOT NULL
);


--
-- Name: admission_document_pages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_document_pages (
    document_id_fk uuid,
    page_number integer NOT NULL,
    title text,
    page_text text,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_admission_document_pages_valid_page_number CHECK ((page_number >= 1))
);


--
-- Name: admission_documents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_documents (
    document_id integer,
    title text NOT NULL,
    document_group text,
    scope_tag character varying(120),
    captured boolean NOT NULL,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: admission_exams; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_exams (
    code character varying(120) NOT NULL,
    name text NOT NULL,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: admission_requirement_nodes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_requirement_nodes (
    requirement_set_id uuid NOT NULL,
    parent_id uuid,
    ordinal integer NOT NULL,
    path_key character varying(512) NOT NULL,
    node_kind character varying(16) NOT NULL,
    operator character varying(16),
    min_count integer,
    exam_id uuid,
    subject_code character varying(120),
    minimum_score numeric(8,2),
    is_choice boolean,
    tiebreak_rank character varying(24),
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_admission_requirement_nodes_node_shape_matches_kind CHECK (((((node_kind)::text = 'operator'::text) AND (operator IS NOT NULL) AND (exam_id IS NULL) AND (minimum_score IS NULL)) OR (((node_kind)::text = 'exam'::text) AND (operator IS NULL) AND (exam_id IS NOT NULL) AND (min_count IS NULL)))),
    CONSTRAINT ck_admission_requirement_nodes_nonnegative_minimum_score CHECK (((minimum_score IS NULL) OR (minimum_score >= (0)::numeric))),
    CONSTRAINT ck_admission_requirement_nodes_parent_not_self CHECK (((parent_id IS NULL) OR (parent_id <> id))),
    CONSTRAINT ck_admission_requirement_nodes_valid_min_count CHECK (((min_count IS NULL) OR (min_count >= 1))),
    CONSTRAINT ck_admission_requirement_nodes_valid_node_kind CHECK (((node_kind)::text = ANY (ARRAY[('operator'::character varying)::text, ('exam'::character varying)::text]))),
    CONSTRAINT ck_admission_requirement_nodes_valid_operator CHECK (((operator IS NULL) OR ((operator)::text = ANY (ARRAY[('AND'::character varying)::text, ('OR'::character varying)::text, ('AT_LEAST'::character varying)::text])))),
    CONSTRAINT ck_admission_requirement_nodes_valid_ordinal CHECK ((ordinal >= 0))
);


--
-- Name: admission_requirement_sets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_requirement_sets (
    campaign_id uuid NOT NULL,
    direction_id uuid,
    applicant_category_text text,
    validation jsonb,
    raw_requirement_tree jsonb,
    source_locator jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    valid_from date,
    valid_to date,
    observed_at timestamp with time zone,
    ingested_at timestamp with time zone DEFAULT now() NOT NULL,
    direction_code character varying(32),
    CONSTRAINT ck_admission_requirement_sets_valid_validity_period CHECK (((valid_from IS NULL) OR (valid_to IS NULL) OR (valid_from <= valid_to)))
);


--
-- Name: admission_result_source_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_result_source_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    result_source_id uuid NOT NULL
);


--
-- Name: admission_result_sources; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_result_sources (
    title text,
    classification character varying(100),
    source_url text,
    retrieved_at timestamp with time zone,
    sha256 character varying(64),
    stored boolean NOT NULL,
    omission_reason text,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_admission_result_sources_valid_sha256 CHECK (((sha256 IS NULL) OR ((sha256)::text ~ '^[0-9a-f]{64}$'::text)))
);


--
-- Name: admission_statistic_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_statistic_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    statistic_id uuid NOT NULL
);


--
-- Name: admission_statistics; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admission_statistics (
    direction_id uuid,
    funding_type_id uuid,
    admission_year integer NOT NULL,
    admission_stage character varying(80),
    competition_type character varying(100),
    funding_type_code character varying(100),
    score numeric(8,2),
    status character varying(40),
    study_form character varying(80),
    snapshot_date date,
    source_locator jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    valid_from date,
    valid_to date,
    observed_at timestamp with time zone,
    ingested_at timestamp with time zone DEFAULT now() NOT NULL,
    direction_code character varying(32),
    CONSTRAINT ck_admission_statistics_nonnegative_score CHECK (((score IS NULL) OR (score >= (0)::numeric))),
    CONSTRAINT ck_admission_statistics_valid_admission_year CHECK (((admission_year >= 1900) AND (admission_year <= 2200))),
    CONSTRAINT ck_admission_statistics_valid_validity_period CHECK (((valid_from IS NULL) OR (valid_to IS NULL) OR (valid_from <= valid_to)))
);


--
-- Name: calendar_event_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.calendar_event_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    calendar_event_id uuid NOT NULL
);


--
-- Name: campaign_calendar_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campaign_calendar_events (
    campaign_id uuid NOT NULL,
    event_code character varying(120),
    label text NOT NULL,
    context text,
    date_value date,
    time_value time without time zone,
    starts_at timestamp with time zone,
    ends_at timestamp with time zone,
    date_text text,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_campaign_calendar_events_valid_time_range CHECK (((starts_at IS NULL) OR (ends_at IS NULL) OR (starts_at <= ends_at)))
);


--
-- Name: campaign_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campaign_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    campaign_id uuid NOT NULL
);


--
-- Name: catalog_course_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_course_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    course_id uuid NOT NULL
);


--
-- Name: catalog_courses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_courses (
    program_id uuid NOT NULL,
    name text NOT NULL,
    description text,
    description_status character varying(100),
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: competition_pool_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.competition_pool_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    pool_id uuid NOT NULL
);


--
-- Name: competition_pool_offerings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.competition_pool_offerings (
    pool_id uuid NOT NULL,
    offering_id uuid NOT NULL,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: competition_pools; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.competition_pools (
    campaign_id uuid NOT NULL,
    direction_id uuid,
    department_id uuid,
    funding_type_id uuid,
    quota_type_id uuid,
    year integer NOT NULL,
    funding_type_code character varying(100),
    quota_type_code character varying(100),
    scope_level character varying(80),
    places integer,
    places_by_source_row jsonb,
    source_locators jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    valid_from date,
    valid_to date,
    observed_at timestamp with time zone,
    ingested_at timestamp with time zone DEFAULT now() NOT NULL,
    direction_code character varying(32),
    department_code character varying(80),
    CONSTRAINT ck_competition_pools_nonnegative_places CHECK (((places IS NULL) OR (places >= 0))),
    CONSTRAINT ck_competition_pools_valid_validity_period CHECK (((valid_from IS NULL) OR (valid_to IS NULL) OR (valid_from <= valid_to))),
    CONSTRAINT ck_competition_pools_valid_year CHECK (((year >= 1900) AND (year <= 2200)))
);


--
-- Name: curriculum_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.curriculum_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    curriculum_item_id uuid NOT NULL
);


--
-- Name: curriculum_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.curriculum_items (
    study_plan_id uuid NOT NULL,
    ordinal integer NOT NULL,
    record_type character varying(80),
    is_data_row boolean,
    source_record_id character varying(120),
    discipline_name text,
    course_number integer,
    semester integer,
    credits numeric(8,2),
    hours integer,
    lecture_hours integer,
    practice_hours integer,
    lab_hours integer,
    self_study_hours integer,
    total_hours integer,
    total_lecture_hours integer,
    total_practice_hours integer,
    total_lab_hours integer,
    total_self_study_hours integer,
    audited_hours integer,
    audited_hours_semester integer,
    semester_weeks integer,
    assessment_type character varying(120),
    education_form character varying(80),
    duration_label character varying(100),
    qualification_label character varying(200),
    department_name text,
    faculty_name text,
    chair_name text,
    source_row jsonb,
    source_document_url text,
    study_plan_url text,
    download_url text,
    source_observed_at timestamp with time zone,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_curriculum_items_nonnegative_credits CHECK (((credits IS NULL) OR (credits >= (0)::numeric))),
    CONSTRAINT ck_curriculum_items_nonnegative_hour_values CHECK ((((course_number IS NULL) OR (course_number >= 0)) AND ((hours IS NULL) OR (hours >= 0)) AND ((lecture_hours IS NULL) OR (lecture_hours >= 0)) AND ((practice_hours IS NULL) OR (practice_hours >= 0)) AND ((lab_hours IS NULL) OR (lab_hours >= 0)) AND ((self_study_hours IS NULL) OR (self_study_hours >= 0)) AND ((total_hours IS NULL) OR (total_hours >= 0)) AND ((total_lecture_hours IS NULL) OR (total_lecture_hours >= 0)) AND ((total_practice_hours IS NULL) OR (total_practice_hours >= 0)) AND ((total_lab_hours IS NULL) OR (total_lab_hours >= 0)) AND ((total_self_study_hours IS NULL) OR (total_self_study_hours >= 0)) AND ((audited_hours IS NULL) OR (audited_hours >= 0)) AND ((audited_hours_semester IS NULL) OR (audited_hours_semester >= 0)) AND ((semester_weeks IS NULL) OR (semester_weeks >= 0)))),
    CONSTRAINT ck_curriculum_items_valid_ordinal CHECK ((ordinal >= 1)),
    CONSTRAINT ck_curriculum_items_valid_semester CHECK (((semester IS NULL) OR (semester >= 1)))
);


--
-- Name: data_releases; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.data_releases (
    id uuid NOT NULL,
    release_key character varying(320) NOT NULL,
    source_bundle_sha256 character varying(64) NOT NULL,
    mapper_version character varying(80) NOT NULL,
    batch_id uuid NOT NULL,
    status character varying(24) NOT NULL,
    schema_revision character varying(64),
    reconciliation_status character varying(32),
    reconciliation_summary jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    committed_at timestamp with time zone,
    CONSTRAINT ck_data_releases_valid_reconciliation_status CHECK (((reconciliation_status IS NULL) OR ((reconciliation_status)::text = ANY (ARRAY[('passed'::character varying)::text, ('passed_with_gaps'::character varying)::text])))),
    CONSTRAINT ck_data_releases_valid_source_bundle_sha256 CHECK (((source_bundle_sha256)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT ck_data_releases_valid_status CHECK (((status)::text = ANY (ARRAY[('staging'::character varying)::text, ('committed'::character varying)::text, ('failed'::character varying)::text])))
);


--
-- Name: department_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.department_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    department_id uuid NOT NULL
);


--
-- Name: departments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.departments (
    university_id uuid NOT NULL,
    official_code character varying(80),
    name text NOT NULL,
    description text,
    faculty_name text,
    address text,
    campus_scope character varying(100),
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: direction_department_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.direction_department_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    direction_department_id uuid NOT NULL
);


--
-- Name: direction_departments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.direction_departments (
    direction_id uuid NOT NULL,
    department_id uuid NOT NULL,
    relation_type character varying(32),
    source_relation_type character varying(100) NOT NULL,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: direction_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.direction_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    direction_id uuid NOT NULL
);


--
-- Name: directions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.directions (
    university_id uuid NOT NULL,
    code character varying(32) NOT NULL,
    name text NOT NULL,
    description text,
    degree_label character varying(200),
    duration_label character varying(100),
    duration_months integer,
    qualification_label character varying(200),
    catalog_course_names jsonb,
    catalog_page_url text,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_directions_valid_duration CHECK (((duration_months IS NULL) OR (duration_months > 0)))
);


--
-- Name: educational_program_departments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.educational_program_departments (
    program_id uuid NOT NULL,
    department_id uuid NOT NULL,
    relation_type character varying(32),
    verification_status character varying(24) NOT NULL,
    source_relation_type character varying(100),
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_educational_program_departments_valid_relation_type CHECK (((relation_type IS NULL) OR ((relation_type)::text = ANY (ARRAY[('owner'::character varying)::text, ('coordinator'::character varying)::text, ('teaching'::character varying)::text])))),
    CONSTRAINT ck_educational_program_departments_valid_verification_status CHECK (((verification_status)::text = ANY (ARRAY[('verified'::character varying)::text, ('unverified'::character varying)::text, ('manual_review'::character varying)::text])))
);


--
-- Name: educational_programs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.educational_programs (
    direction_id uuid NOT NULL,
    code character varying(64) NOT NULL,
    source_code character varying(100),
    name text NOT NULL,
    description text,
    campus_scope character varying(100),
    catalog_course_names jsonb,
    catalog_page_url text,
    study_plan_url text,
    source_card_position jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_educational_programs_valid_campus_scope CHECK (((campus_scope IS NULL) OR ((campus_scope)::text = ANY (ARRAY[('head_moscow'::character varying)::text, ('other'::character varying)::text, ('unknown'::character varying)::text]))))
);


--
-- Name: exam_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.exam_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    exam_id uuid NOT NULL
);


--
-- Name: funding_type_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.funding_type_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    funding_type_id uuid NOT NULL
);


--
-- Name: funding_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.funding_types (
    code character varying(100) NOT NULL,
    name text NOT NULL,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: historical_admission_statistics; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.historical_admission_statistics (
    direction_id uuid,
    department_id uuid,
    funding_type_id uuid,
    admission_year integer NOT NULL,
    outcome_type character varying(100) NOT NULL,
    scope_type character varying(80),
    scope_label character varying(160),
    funding_type_code character varying(100),
    study_form character varying(80),
    admitted_count integer,
    minimum_score numeric(8,2),
    maximum_score numeric(8,2),
    average_score numeric(8,2),
    campus_scope character varying(120),
    snapshot_date date,
    finality_note text,
    source_locator jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    valid_from date,
    valid_to date,
    observed_at timestamp with time zone,
    ingested_at timestamp with time zone DEFAULT now() NOT NULL,
    direction_code character varying(32),
    department_code character varying(80),
    CONSTRAINT ck_historical_admission_statistics_nonnegative_admitted_count CHECK (((admitted_count IS NULL) OR (admitted_count >= 0))),
    CONSTRAINT ck_historical_admission_statistics_nonnegative_average_score CHECK (((average_score IS NULL) OR (average_score >= (0)::numeric))),
    CONSTRAINT ck_historical_admission_statistics_nonnegative_maximum_score CHECK (((maximum_score IS NULL) OR (maximum_score >= (0)::numeric))),
    CONSTRAINT ck_historical_admission_statistics_nonnegative_minimum_score CHECK (((minimum_score IS NULL) OR (minimum_score >= (0)::numeric))),
    CONSTRAINT ck_historical_admission_statistics_valid_admission_year CHECK (((admission_year >= 1900) AND (admission_year <= 2200))),
    CONSTRAINT ck_historical_admission_statistics_valid_validity_period CHECK (((valid_from IS NULL) OR (valid_to IS NULL) OR (valid_from <= valid_to)))
);


--
-- Name: historical_statistic_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.historical_statistic_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    statistic_id uuid NOT NULL
);


--
-- Name: import_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.import_batches (
    id uuid NOT NULL,
    source_bundle_sha256 character varying(64) NOT NULL,
    mapper_version character varying(80) NOT NULL,
    status character varying(24) NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    finished_at timestamp with time zone,
    validation_report jsonb,
    row_counts jsonb,
    failure_code character varying(80),
    CONSTRAINT ck_import_batches_valid_source_bundle_sha256 CHECK (((source_bundle_sha256)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT ck_import_batches_valid_status CHECK (((status)::text = ANY (ARRAY[('validated'::character varying)::text, ('staging'::character varying)::text, ('committed'::character varying)::text, ('failed'::character varying)::text])))
);


--
-- Name: individual_achievement_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.individual_achievement_policies (
    campaign_id uuid,
    campaign_year integer,
    achievement_name text NOT NULL,
    additional_points numeric(8,2),
    required_document text,
    row_number integer,
    source_locator jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    valid_from date,
    valid_to date,
    observed_at timestamp with time zone,
    ingested_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_individual_achievement_policies_nonnegative_addition_dd04 CHECK (((additional_points IS NULL) OR (additional_points >= (0)::numeric))),
    CONSTRAINT ck_individual_achievement_policies_valid_validity_period CHECK (((valid_from IS NULL) OR (valid_to IS NULL) OR (valid_from <= valid_to)))
);


--
-- Name: manual_review_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.manual_review_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    manual_review_id uuid NOT NULL
);


--
-- Name: manual_review_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.manual_review_items (
    status character varying(16) DEFAULT 'open'::character varying NOT NULL,
    issue_code character varying(100) NOT NULL,
    subject_type character varying(100),
    subject_key character varying(512),
    source_key character varying(512),
    target_key character varying(512),
    candidate_keys jsonb,
    summary text NOT NULL,
    source_artifact_id uuid,
    source_locator jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_manual_review_items_valid_status CHECK (((status)::text = ANY (ARRAY[('open'::character varying)::text, ('resolved'::character varying)::text, ('dismissed'::character varying)::text])))
);


--
-- Name: migration_audit; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.migration_audit (
    id bigint NOT NULL,
    migration_revision character varying(64) NOT NULL,
    operation character varying(24) NOT NULL,
    applied_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_migration_audit_valid_operation CHECK (((operation)::text = 'upgrade'::text))
);


--
-- Name: migration_audit_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.migration_audit ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.migration_audit_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: offering_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.offering_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    offering_id uuid NOT NULL
);


--
-- Name: offering_requirement_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.offering_requirement_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    link_id uuid NOT NULL
);


--
-- Name: offering_requirement_links; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.offering_requirement_links (
    offering_id uuid NOT NULL,
    requirement_set_id uuid NOT NULL,
    relation_type character varying(100) NOT NULL,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_offering_requirement_links_valid_relation_type CHECK (((relation_type)::text = ANY (ARRAY[('offering_has_exam_requirement_for_direction'::character varying)::text, ('offering_has_direction_exam_requirement'::character varying)::text])))
);


--
-- Name: place_quota_assertions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.place_quota_assertions (
    campaign_id uuid NOT NULL,
    pool_id uuid,
    funding_type_id uuid,
    quota_type_id uuid,
    places integer NOT NULL,
    scope_level character varying(80),
    source_locators jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    valid_from date,
    valid_to date,
    observed_at timestamp with time zone,
    ingested_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_place_quota_assertions_nonnegative_places CHECK ((places >= 0)),
    CONSTRAINT ck_place_quota_assertions_valid_validity_period CHECK (((valid_from IS NULL) OR (valid_to IS NULL) OR (valid_from <= valid_to)))
);


--
-- Name: place_quota_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.place_quota_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    assertion_id uuid NOT NULL
);


--
-- Name: pool_offering_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pool_offering_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    pool_offering_id uuid NOT NULL
);


--
-- Name: program_department_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.program_department_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    program_department_id uuid NOT NULL
);


--
-- Name: program_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.program_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    program_id uuid NOT NULL
);


--
-- Name: program_offerings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.program_offerings (
    campaign_id uuid NOT NULL,
    direction_id uuid,
    program_id uuid,
    department_id uuid,
    year integer NOT NULL,
    study_form character varying(80),
    language character varying(80),
    study_duration_label character varying(100),
    program_name_in_document text,
    campus_scope character varying(100),
    catalog_join_status character varying(100),
    source_locator jsonb,
    source_row jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    direction_code character varying(32),
    department_code character varying(80),
    CONSTRAINT ck_program_offerings_valid_year CHECK (((year >= 1900) AND (year <= 2200)))
);


--
-- Name: quota_type_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.quota_type_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    quota_type_id uuid NOT NULL
);


--
-- Name: quota_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.quota_types (
    code character varying(100) NOT NULL,
    name text NOT NULL,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: requirement_node_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.requirement_node_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    requirement_node_id uuid NOT NULL
);


--
-- Name: requirement_set_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.requirement_set_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    requirement_set_id uuid NOT NULL
);


--
-- Name: rule_pack_versions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rule_pack_versions (
    id uuid NOT NULL,
    rule_pack_id uuid NOT NULL,
    scope_id uuid NOT NULL,
    version integer NOT NULL,
    status character varying(16) NOT NULL,
    checksum character varying(64) NOT NULL,
    valid_during daterange NOT NULL,
    body jsonb NOT NULL,
    published_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_rule_pack_versions_nonempty_validity_range CHECK (((NOT isempty(valid_during)) AND (NOT lower_inf(valid_during)))),
    CONSTRAINT ck_rule_pack_versions_valid_checksum CHECK (((checksum)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT ck_rule_pack_versions_valid_status CHECK (((status)::text = ANY (ARRAY[('draft'::character varying)::text, ('published'::character varying)::text, ('retired'::character varying)::text]))),
    CONSTRAINT ck_rule_pack_versions_valid_version CHECK ((version >= 1))
);


--
-- Name: rule_packs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rule_packs (
    id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    name text NOT NULL,
    description text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: rule_scopes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rule_scopes (
    id uuid NOT NULL,
    scope_key character varying(512) NOT NULL,
    university_key character varying(256),
    campaign_year integer,
    education_level_code character varying(80),
    audience_code character varying(80),
    surface_code character varying(80),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_rule_scopes_valid_campaign_year CHECK (((campaign_year IS NULL) OR ((campaign_year >= 1900) AND (campaign_year <= 2200))))
);


--
-- Name: service_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.service_metadata (
    metadata_key character varying(128) NOT NULL,
    metadata_value character varying(512) NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: source_artifacts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.source_artifacts (
    source_type character varying(100),
    requested_url text,
    final_url text,
    fetched_at timestamp with time zone,
    sha256 character varying(64),
    content_type character varying(160),
    byte_size bigint,
    status_code integer,
    raw_path text,
    storage_status character varying(48) NOT NULL,
    note text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_source_artifacts_nonnegative_byte_size CHECK (((byte_size IS NULL) OR (byte_size >= 0))),
    CONSTRAINT ck_source_artifacts_valid_sha256 CHECK (((sha256 IS NULL) OR ((sha256)::text ~ '^[0-9a-f]{64}$'::text)))
);


--
-- Name: source_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.source_evidence (
    source_artifact_id uuid NOT NULL,
    field_path character varying(512) NOT NULL,
    locator jsonb,
    quoted_fragment text,
    claim text,
    observed_at timestamp with time zone,
    verification_status character varying(24) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_source_evidence_nonempty_field_path CHECK ((length((field_path)::text) > 0)),
    CONSTRAINT ck_source_evidence_valid_verification_status CHECK (((verification_status)::text = ANY (ARRAY[('source_backed'::character varying)::text, ('unverified'::character varying)::text, ('manual_review'::character varying)::text])))
);


--
-- Name: source_observations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.source_observations (
    dataset_name character varying(100) NOT NULL,
    payload jsonb NOT NULL,
    source_artifact_id uuid,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: source_relationship_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.source_relationship_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    relationship_id uuid NOT NULL
);


--
-- Name: source_relationships; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.source_relationships (
    relation_type character varying(100) NOT NULL,
    source_key character varying(512) NOT NULL,
    target_key character varying(512) NOT NULL,
    evidence_kind character varying(100),
    source_artifact_id uuid,
    source_url text,
    source_locator jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_source_relationships_source_key_present CHECK ((length((source_key)::text) > 0)),
    CONSTRAINT ck_source_relationships_target_key_present CHECK ((length((target_key)::text) > 0))
);


--
-- Name: study_plan_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.study_plan_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    study_plan_id uuid NOT NULL
);


--
-- Name: study_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.study_plans (
    program_id uuid,
    profile_link_status character varying(24) NOT NULL,
    status character varying(24) NOT NULL,
    education_year integer,
    start_year integer,
    version_label character varying(160),
    source_version character varying(160),
    profile_code character varying(100),
    header_profile_code character varying(100),
    profile_name_in_plan text,
    study_form character varying(80),
    duration_label character varying(100),
    semester_count integer,
    total_academic_hours integer,
    total_astronomical_hours integer,
    semester_totals jsonb,
    document_url text,
    download_url text,
    study_plan_url text,
    unavailable_reason text,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    CONSTRAINT ck_study_plans_nonnegative_total_academic_hours CHECK (((total_academic_hours IS NULL) OR (total_academic_hours >= 0))),
    CONSTRAINT ck_study_plans_nonnegative_total_astronomical_hours CHECK (((total_astronomical_hours IS NULL) OR (total_astronomical_hours >= 0))),
    CONSTRAINT ck_study_plans_valid_education_year CHECK (((education_year IS NULL) OR (education_year >= 1900))),
    CONSTRAINT ck_study_plans_valid_profile_link_status CHECK (((profile_link_status)::text = ANY (ARRAY[('verified'::character varying)::text, ('unverified'::character varying)::text, ('unresolved'::character varying)::text, ('manual_review'::character varying)::text]))),
    CONSTRAINT ck_study_plans_valid_semester_count CHECK (((semester_count IS NULL) OR (semester_count >= 0))),
    CONSTRAINT ck_study_plans_valid_status CHECK (((status)::text = ANY (ARRAY[('parsed'::character varying)::text, ('unavailable'::character varying)::text, ('unverified'::character varying)::text])))
);


--
-- Name: subject_classification_runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.subject_classification_runs (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(200) NOT NULL,
    taxonomy_key character varying(100) NOT NULL,
    taxonomy_version character varying(40) NOT NULL,
    provider character varying(80) NOT NULL,
    requested_model character varying(120) NOT NULL,
    resolved_model_version character varying(120) NOT NULL,
    prompt_version character varying(80) NOT NULL,
    prompt_sha256 character varying(64) NOT NULL,
    source_bundle_sha256 character varying(64) NOT NULL,
    source_input_sha256 character varying(64) NOT NULL,
    result_sha256 character varying(64) NOT NULL,
    status character varying(24) NOT NULL,
    expected_count integer NOT NULL,
    classified_count integer NOT NULL,
    failed_count integer DEFAULT 0 NOT NULL,
    cost_rub numeric(14,8),
    usage jsonb,
    started_at timestamp with time zone NOT NULL,
    completed_at timestamp with time zone NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_subject_classification_runs_ck_subject_classificatio_568a CHECK (((result_sha256)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT ck_subject_classification_runs_ck_subject_classificatio_5bcb CHECK ((failed_count = 0)),
    CONSTRAINT ck_subject_classification_runs_ck_subject_classificatio_8fd6 CHECK (((status)::text = 'complete'::text)),
    CONSTRAINT ck_subject_classification_runs_ck_subject_classificatio_cf56 CHECK (((prompt_sha256)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT ck_subject_classification_runs_ck_subject_classificatio_dc30 CHECK (((source_input_sha256)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT ck_subject_classification_runs_ck_subject_classificatio_f38d CHECK (((expected_count > 0) AND (classified_count = expected_count))),
    CONSTRAINT ck_subject_classification_runs_ck_subject_classificatio_fa8b CHECK (((cost_rub IS NULL) OR (cost_rub >= (0)::numeric))),
    CONSTRAINT ck_subject_classification_runs_ck_subject_classificatio_fdaf CHECK (((source_bundle_sha256)::text ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: subject_classifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.subject_classifications (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    run_id uuid NOT NULL,
    catalog_course_id uuid,
    curriculum_item_id uuid,
    taxonomy_key character varying(100) NOT NULL,
    taxonomy_version character varying(40) NOT NULL,
    category_code character varying(8) NOT NULL,
    input_sha256 character varying(64) NOT NULL,
    confidence numeric(6,5) NOT NULL,
    probabilities jsonb NOT NULL,
    jev_answer jsonb NOT NULL,
    review_reasons jsonb NOT NULL,
    review_status character varying(24) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_subject_classifications_ck_subject_classifications_e_da77 CHECK ((num_nonnulls(catalog_course_id, curriculum_item_id) = 1)),
    CONSTRAINT ck_subject_classifications_ck_subject_classifications_v_74b4 CHECK (((confidence >= (0)::numeric) AND (confidence <= (1)::numeric))),
    CONSTRAINT ck_subject_classifications_ck_subject_classifications_v_b5e4 CHECK (((review_status)::text = ANY (ARRAY[('classified'::character varying)::text, ('needs_review'::character varying)::text]))),
    CONSTRAINT ck_subject_classifications_ck_subject_classifications_v_f858 CHECK (((input_sha256)::text ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: subject_taxonomies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.subject_taxonomies (
    taxonomy_key character varying(100) NOT NULL,
    taxonomy_version character varying(40) NOT NULL,
    name text NOT NULL,
    description text NOT NULL
);


--
-- Name: subject_taxonomy_categories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.subject_taxonomy_categories (
    taxonomy_key character varying(100) NOT NULL,
    taxonomy_version character varying(40) NOT NULL,
    category_code character varying(8) NOT NULL,
    ordinal integer NOT NULL,
    name text NOT NULL,
    definition text NOT NULL,
    CONSTRAINT ck_subject_taxonomy_categories_ck_subject_taxonomy_cate_f763 CHECK (((ordinal >= 1) AND (ordinal <= 16)))
);


--
-- Name: tuition_assertions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tuition_assertions (
    direction_id uuid,
    direction_code character varying(32),
    direction_name text,
    amount numeric(14,2),
    currency character varying(3),
    academic_year_label character varying(80),
    table_category character varying(120),
    campus_scope character varying(120),
    raw_cells jsonb,
    source_locator jsonb,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    valid_from date,
    valid_to date,
    observed_at timestamp with time zone,
    ingested_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_tuition_assertions_nonnegative_amount CHECK (((amount IS NULL) OR (amount >= (0)::numeric))),
    CONSTRAINT ck_tuition_assertions_valid_validity_period CHECK (((valid_from IS NULL) OR (valid_to IS NULL) OR (valid_from <= valid_to)))
);


--
-- Name: tuition_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tuition_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    tuition_assertion_id uuid NOT NULL
);


--
-- Name: universities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.universities (
    official_code character varying(80),
    name text NOT NULL,
    city character varying(120),
    official_site text,
    identity_source_note text,
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL
);


--
-- Name: university_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.university_evidence (
    id uuid NOT NULL,
    release_id uuid NOT NULL,
    external_key character varying(512) NOT NULL,
    evidence_id uuid NOT NULL,
    university_id uuid NOT NULL
);


--
-- Name: academic_data_alembic_version academic_data_alembic_version_pkc; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.academic_data_alembic_version
    ADD CONSTRAINT academic_data_alembic_version_pkc PRIMARY KEY (version_num);


--
-- Name: rule_pack_versions ex_rule_pack_versions_published_scope_period; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_pack_versions
    ADD CONSTRAINT ex_rule_pack_versions_published_scope_period EXCLUDE USING gist (scope_id WITH =, valid_during WITH &&) WHERE (((status)::text = 'published'::text));


--
-- Name: achievement_evidence pk_achievement_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.achievement_evidence
    ADD CONSTRAINT pk_achievement_evidence PRIMARY KEY (id);


--
-- Name: active_data_release pk_active_data_release; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_data_release
    ADD CONSTRAINT pk_active_data_release PRIMARY KEY (slot_key);


--
-- Name: admission_campaigns pk_admission_campaigns; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_campaigns
    ADD CONSTRAINT pk_admission_campaigns PRIMARY KEY (id);


--
-- Name: admission_document_evidence pk_admission_document_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_evidence
    ADD CONSTRAINT pk_admission_document_evidence PRIMARY KEY (id);


--
-- Name: admission_document_page_evidence pk_admission_document_page_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_page_evidence
    ADD CONSTRAINT pk_admission_document_page_evidence PRIMARY KEY (id);


--
-- Name: admission_document_pages pk_admission_document_pages; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_pages
    ADD CONSTRAINT pk_admission_document_pages PRIMARY KEY (id);


--
-- Name: admission_documents pk_admission_documents; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_documents
    ADD CONSTRAINT pk_admission_documents PRIMARY KEY (id);


--
-- Name: admission_exams pk_admission_exams; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_exams
    ADD CONSTRAINT pk_admission_exams PRIMARY KEY (id);


--
-- Name: admission_requirement_nodes pk_admission_requirement_nodes; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT pk_admission_requirement_nodes PRIMARY KEY (id);


--
-- Name: admission_requirement_sets pk_admission_requirement_sets; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_sets
    ADD CONSTRAINT pk_admission_requirement_sets PRIMARY KEY (id);


--
-- Name: admission_result_source_evidence pk_admission_result_source_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_source_evidence
    ADD CONSTRAINT pk_admission_result_source_evidence PRIMARY KEY (id);


--
-- Name: admission_result_sources pk_admission_result_sources; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_sources
    ADD CONSTRAINT pk_admission_result_sources PRIMARY KEY (id);


--
-- Name: admission_statistic_evidence pk_admission_statistic_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistic_evidence
    ADD CONSTRAINT pk_admission_statistic_evidence PRIMARY KEY (id);


--
-- Name: admission_statistics pk_admission_statistics; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistics
    ADD CONSTRAINT pk_admission_statistics PRIMARY KEY (id);


--
-- Name: calendar_event_evidence pk_calendar_event_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.calendar_event_evidence
    ADD CONSTRAINT pk_calendar_event_evidence PRIMARY KEY (id);


--
-- Name: campaign_calendar_events pk_campaign_calendar_events; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_calendar_events
    ADD CONSTRAINT pk_campaign_calendar_events PRIMARY KEY (id);


--
-- Name: campaign_evidence pk_campaign_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_evidence
    ADD CONSTRAINT pk_campaign_evidence PRIMARY KEY (id);


--
-- Name: catalog_course_evidence pk_catalog_course_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_course_evidence
    ADD CONSTRAINT pk_catalog_course_evidence PRIMARY KEY (id);


--
-- Name: catalog_courses pk_catalog_courses; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_courses
    ADD CONSTRAINT pk_catalog_courses PRIMARY KEY (id);


--
-- Name: competition_pool_evidence pk_competition_pool_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_evidence
    ADD CONSTRAINT pk_competition_pool_evidence PRIMARY KEY (id);


--
-- Name: competition_pool_offerings pk_competition_pool_offerings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_offerings
    ADD CONSTRAINT pk_competition_pool_offerings PRIMARY KEY (id);


--
-- Name: competition_pools pk_competition_pools; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pools
    ADD CONSTRAINT pk_competition_pools PRIMARY KEY (id);


--
-- Name: curriculum_evidence pk_curriculum_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_evidence
    ADD CONSTRAINT pk_curriculum_evidence PRIMARY KEY (id);


--
-- Name: curriculum_items pk_curriculum_items; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_items
    ADD CONSTRAINT pk_curriculum_items PRIMARY KEY (id);


--
-- Name: data_releases pk_data_releases; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_releases
    ADD CONSTRAINT pk_data_releases PRIMARY KEY (id);


--
-- Name: department_evidence pk_department_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.department_evidence
    ADD CONSTRAINT pk_department_evidence PRIMARY KEY (id);


--
-- Name: departments pk_departments; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.departments
    ADD CONSTRAINT pk_departments PRIMARY KEY (id);


--
-- Name: direction_department_evidence pk_direction_department_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_department_evidence
    ADD CONSTRAINT pk_direction_department_evidence PRIMARY KEY (id);


--
-- Name: direction_departments pk_direction_departments; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_departments
    ADD CONSTRAINT pk_direction_departments PRIMARY KEY (id);


--
-- Name: direction_evidence pk_direction_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_evidence
    ADD CONSTRAINT pk_direction_evidence PRIMARY KEY (id);


--
-- Name: directions pk_directions; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.directions
    ADD CONSTRAINT pk_directions PRIMARY KEY (id);


--
-- Name: educational_program_departments pk_educational_program_departments; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_program_departments
    ADD CONSTRAINT pk_educational_program_departments PRIMARY KEY (id);


--
-- Name: educational_programs pk_educational_programs; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_programs
    ADD CONSTRAINT pk_educational_programs PRIMARY KEY (id);


--
-- Name: exam_evidence pk_exam_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exam_evidence
    ADD CONSTRAINT pk_exam_evidence PRIMARY KEY (id);


--
-- Name: funding_type_evidence pk_funding_type_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_type_evidence
    ADD CONSTRAINT pk_funding_type_evidence PRIMARY KEY (id);


--
-- Name: funding_types pk_funding_types; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_types
    ADD CONSTRAINT pk_funding_types PRIMARY KEY (id);


--
-- Name: historical_admission_statistics pk_historical_admission_statistics; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_admission_statistics
    ADD CONSTRAINT pk_historical_admission_statistics PRIMARY KEY (id);


--
-- Name: historical_statistic_evidence pk_historical_statistic_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_statistic_evidence
    ADD CONSTRAINT pk_historical_statistic_evidence PRIMARY KEY (id);


--
-- Name: import_batches pk_import_batches; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.import_batches
    ADD CONSTRAINT pk_import_batches PRIMARY KEY (id);


--
-- Name: individual_achievement_policies pk_individual_achievement_policies; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.individual_achievement_policies
    ADD CONSTRAINT pk_individual_achievement_policies PRIMARY KEY (id);


--
-- Name: manual_review_evidence pk_manual_review_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_evidence
    ADD CONSTRAINT pk_manual_review_evidence PRIMARY KEY (id);


--
-- Name: manual_review_items pk_manual_review_items; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_items
    ADD CONSTRAINT pk_manual_review_items PRIMARY KEY (id);


--
-- Name: migration_audit pk_migration_audit; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.migration_audit
    ADD CONSTRAINT pk_migration_audit PRIMARY KEY (id);


--
-- Name: offering_evidence pk_offering_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_evidence
    ADD CONSTRAINT pk_offering_evidence PRIMARY KEY (id);


--
-- Name: offering_requirement_evidence pk_offering_requirement_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_evidence
    ADD CONSTRAINT pk_offering_requirement_evidence PRIMARY KEY (id);


--
-- Name: offering_requirement_links pk_offering_requirement_links; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_links
    ADD CONSTRAINT pk_offering_requirement_links PRIMARY KEY (id);


--
-- Name: place_quota_assertions pk_place_quota_assertions; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_assertions
    ADD CONSTRAINT pk_place_quota_assertions PRIMARY KEY (id);


--
-- Name: place_quota_evidence pk_place_quota_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_evidence
    ADD CONSTRAINT pk_place_quota_evidence PRIMARY KEY (id);


--
-- Name: pool_offering_evidence pk_pool_offering_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pool_offering_evidence
    ADD CONSTRAINT pk_pool_offering_evidence PRIMARY KEY (id);


--
-- Name: program_department_evidence pk_program_department_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_department_evidence
    ADD CONSTRAINT pk_program_department_evidence PRIMARY KEY (id);


--
-- Name: program_evidence pk_program_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_evidence
    ADD CONSTRAINT pk_program_evidence PRIMARY KEY (id);


--
-- Name: program_offerings pk_program_offerings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_offerings
    ADD CONSTRAINT pk_program_offerings PRIMARY KEY (id);


--
-- Name: quota_type_evidence pk_quota_type_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_type_evidence
    ADD CONSTRAINT pk_quota_type_evidence PRIMARY KEY (id);


--
-- Name: quota_types pk_quota_types; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_types
    ADD CONSTRAINT pk_quota_types PRIMARY KEY (id);


--
-- Name: requirement_node_evidence pk_requirement_node_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_node_evidence
    ADD CONSTRAINT pk_requirement_node_evidence PRIMARY KEY (id);


--
-- Name: requirement_set_evidence pk_requirement_set_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_set_evidence
    ADD CONSTRAINT pk_requirement_set_evidence PRIMARY KEY (id);


--
-- Name: rule_pack_versions pk_rule_pack_versions; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_pack_versions
    ADD CONSTRAINT pk_rule_pack_versions PRIMARY KEY (id);


--
-- Name: rule_packs pk_rule_packs; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_packs
    ADD CONSTRAINT pk_rule_packs PRIMARY KEY (id);


--
-- Name: rule_scopes pk_rule_scopes; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_scopes
    ADD CONSTRAINT pk_rule_scopes PRIMARY KEY (id);


--
-- Name: service_metadata pk_service_metadata; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.service_metadata
    ADD CONSTRAINT pk_service_metadata PRIMARY KEY (metadata_key);


--
-- Name: source_artifacts pk_source_artifacts; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_artifacts
    ADD CONSTRAINT pk_source_artifacts PRIMARY KEY (id);


--
-- Name: source_evidence pk_source_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_evidence
    ADD CONSTRAINT pk_source_evidence PRIMARY KEY (id);


--
-- Name: source_observations pk_source_observations; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_observations
    ADD CONSTRAINT pk_source_observations PRIMARY KEY (id);


--
-- Name: source_relationship_evidence pk_source_relationship_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationship_evidence
    ADD CONSTRAINT pk_source_relationship_evidence PRIMARY KEY (id);


--
-- Name: source_relationships pk_source_relationships; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationships
    ADD CONSTRAINT pk_source_relationships PRIMARY KEY (id);


--
-- Name: study_plan_evidence pk_study_plan_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plan_evidence
    ADD CONSTRAINT pk_study_plan_evidence PRIMARY KEY (id);


--
-- Name: study_plans pk_study_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plans
    ADD CONSTRAINT pk_study_plans PRIMARY KEY (id);


--
-- Name: subject_classification_runs pk_subject_classification_runs; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classification_runs
    ADD CONSTRAINT pk_subject_classification_runs PRIMARY KEY (id);


--
-- Name: subject_classifications pk_subject_classifications; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classifications
    ADD CONSTRAINT pk_subject_classifications PRIMARY KEY (id);


--
-- Name: subject_taxonomies pk_subject_taxonomies; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_taxonomies
    ADD CONSTRAINT pk_subject_taxonomies PRIMARY KEY (taxonomy_key, taxonomy_version);


--
-- Name: subject_taxonomy_categories pk_subject_taxonomy_categories; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_taxonomy_categories
    ADD CONSTRAINT pk_subject_taxonomy_categories PRIMARY KEY (taxonomy_key, taxonomy_version, category_code);


--
-- Name: tuition_assertions pk_tuition_assertions; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_assertions
    ADD CONSTRAINT pk_tuition_assertions PRIMARY KEY (id);


--
-- Name: tuition_evidence pk_tuition_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_evidence
    ADD CONSTRAINT pk_tuition_evidence PRIMARY KEY (id);


--
-- Name: universities pk_universities; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.universities
    ADD CONSTRAINT pk_universities PRIMARY KEY (id);


--
-- Name: university_evidence pk_university_evidence; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.university_evidence
    ADD CONSTRAINT pk_university_evidence PRIMARY KEY (id);


--
-- Name: achievement_evidence uq_achievement_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.achievement_evidence
    ADD CONSTRAINT uq_achievement_evidence_evidence_target UNIQUE (release_id, evidence_id, achievement_policy_id);


--
-- Name: achievement_evidence uq_achievement_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.achievement_evidence
    ADD CONSTRAINT uq_achievement_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: achievement_evidence uq_achievement_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.achievement_evidence
    ADD CONSTRAINT uq_achievement_evidence_release_id UNIQUE (release_id, id);


--
-- Name: active_data_release uq_active_data_release_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_data_release
    ADD CONSTRAINT uq_active_data_release_release_id UNIQUE (release_id);


--
-- Name: admission_campaigns uq_admission_campaigns_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_campaigns
    ADD CONSTRAINT uq_admission_campaigns_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_campaigns uq_admission_campaigns_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_campaigns
    ADD CONSTRAINT uq_admission_campaigns_release_id UNIQUE (release_id, id);


--
-- Name: admission_document_evidence uq_admission_document_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_evidence
    ADD CONSTRAINT uq_admission_document_evidence_evidence_target UNIQUE (release_id, evidence_id, document_id);


--
-- Name: admission_document_evidence uq_admission_document_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_evidence
    ADD CONSTRAINT uq_admission_document_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_document_evidence uq_admission_document_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_evidence
    ADD CONSTRAINT uq_admission_document_evidence_release_id UNIQUE (release_id, id);


--
-- Name: admission_document_page_evidence uq_admission_document_page_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_page_evidence
    ADD CONSTRAINT uq_admission_document_page_evidence_evidence_target UNIQUE (release_id, evidence_id, page_id);


--
-- Name: admission_document_page_evidence uq_admission_document_page_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_page_evidence
    ADD CONSTRAINT uq_admission_document_page_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_document_page_evidence uq_admission_document_page_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_page_evidence
    ADD CONSTRAINT uq_admission_document_page_evidence_release_id UNIQUE (release_id, id);


--
-- Name: admission_document_pages uq_admission_document_pages_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_pages
    ADD CONSTRAINT uq_admission_document_pages_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_document_pages uq_admission_document_pages_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_pages
    ADD CONSTRAINT uq_admission_document_pages_release_id UNIQUE (release_id, id);


--
-- Name: admission_documents uq_admission_documents_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_documents
    ADD CONSTRAINT uq_admission_documents_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_documents uq_admission_documents_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_documents
    ADD CONSTRAINT uq_admission_documents_release_id UNIQUE (release_id, id);


--
-- Name: admission_exams uq_admission_exams_release_code; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_exams
    ADD CONSTRAINT uq_admission_exams_release_code UNIQUE (release_id, code);


--
-- Name: admission_exams uq_admission_exams_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_exams
    ADD CONSTRAINT uq_admission_exams_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_exams uq_admission_exams_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_exams
    ADD CONSTRAINT uq_admission_exams_release_id UNIQUE (release_id, id);


--
-- Name: admission_requirement_nodes uq_admission_requirement_nodes_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT uq_admission_requirement_nodes_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_requirement_nodes uq_admission_requirement_nodes_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT uq_admission_requirement_nodes_release_id UNIQUE (release_id, id);


--
-- Name: admission_requirement_sets uq_admission_requirement_sets_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_sets
    ADD CONSTRAINT uq_admission_requirement_sets_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_requirement_sets uq_admission_requirement_sets_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_sets
    ADD CONSTRAINT uq_admission_requirement_sets_release_id UNIQUE (release_id, id);


--
-- Name: admission_result_source_evidence uq_admission_result_source_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_source_evidence
    ADD CONSTRAINT uq_admission_result_source_evidence_evidence_target UNIQUE (release_id, evidence_id, result_source_id);


--
-- Name: admission_result_source_evidence uq_admission_result_source_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_source_evidence
    ADD CONSTRAINT uq_admission_result_source_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_result_source_evidence uq_admission_result_source_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_source_evidence
    ADD CONSTRAINT uq_admission_result_source_evidence_release_id UNIQUE (release_id, id);


--
-- Name: admission_result_sources uq_admission_result_sources_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_sources
    ADD CONSTRAINT uq_admission_result_sources_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_result_sources uq_admission_result_sources_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_sources
    ADD CONSTRAINT uq_admission_result_sources_release_id UNIQUE (release_id, id);


--
-- Name: admission_statistic_evidence uq_admission_statistic_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistic_evidence
    ADD CONSTRAINT uq_admission_statistic_evidence_evidence_target UNIQUE (release_id, evidence_id, statistic_id);


--
-- Name: admission_statistic_evidence uq_admission_statistic_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistic_evidence
    ADD CONSTRAINT uq_admission_statistic_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_statistic_evidence uq_admission_statistic_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistic_evidence
    ADD CONSTRAINT uq_admission_statistic_evidence_release_id UNIQUE (release_id, id);


--
-- Name: admission_statistics uq_admission_statistics_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistics
    ADD CONSTRAINT uq_admission_statistics_release_external_key UNIQUE (release_id, external_key);


--
-- Name: admission_statistics uq_admission_statistics_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistics
    ADD CONSTRAINT uq_admission_statistics_release_id UNIQUE (release_id, id);


--
-- Name: calendar_event_evidence uq_calendar_event_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.calendar_event_evidence
    ADD CONSTRAINT uq_calendar_event_evidence_evidence_target UNIQUE (release_id, evidence_id, calendar_event_id);


--
-- Name: calendar_event_evidence uq_calendar_event_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.calendar_event_evidence
    ADD CONSTRAINT uq_calendar_event_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: calendar_event_evidence uq_calendar_event_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.calendar_event_evidence
    ADD CONSTRAINT uq_calendar_event_evidence_release_id UNIQUE (release_id, id);


--
-- Name: campaign_calendar_events uq_campaign_calendar_events_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_calendar_events
    ADD CONSTRAINT uq_campaign_calendar_events_release_external_key UNIQUE (release_id, external_key);


--
-- Name: campaign_calendar_events uq_campaign_calendar_events_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_calendar_events
    ADD CONSTRAINT uq_campaign_calendar_events_release_id UNIQUE (release_id, id);


--
-- Name: campaign_evidence uq_campaign_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_evidence
    ADD CONSTRAINT uq_campaign_evidence_evidence_target UNIQUE (release_id, evidence_id, campaign_id);


--
-- Name: campaign_evidence uq_campaign_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_evidence
    ADD CONSTRAINT uq_campaign_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: campaign_evidence uq_campaign_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_evidence
    ADD CONSTRAINT uq_campaign_evidence_release_id UNIQUE (release_id, id);


--
-- Name: admission_campaigns uq_campaign_identity; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_campaigns
    ADD CONSTRAINT uq_campaign_identity UNIQUE (release_id, university_id, year, campaign_kind);


--
-- Name: catalog_course_evidence uq_catalog_course_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_course_evidence
    ADD CONSTRAINT uq_catalog_course_evidence_evidence_target UNIQUE (release_id, evidence_id, course_id);


--
-- Name: catalog_course_evidence uq_catalog_course_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_course_evidence
    ADD CONSTRAINT uq_catalog_course_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: catalog_course_evidence uq_catalog_course_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_course_evidence
    ADD CONSTRAINT uq_catalog_course_evidence_release_id UNIQUE (release_id, id);


--
-- Name: catalog_courses uq_catalog_courses_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_courses
    ADD CONSTRAINT uq_catalog_courses_release_external_key UNIQUE (release_id, external_key);


--
-- Name: catalog_courses uq_catalog_courses_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_courses
    ADD CONSTRAINT uq_catalog_courses_release_id UNIQUE (release_id, id);


--
-- Name: competition_pool_evidence uq_competition_pool_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_evidence
    ADD CONSTRAINT uq_competition_pool_evidence_evidence_target UNIQUE (release_id, evidence_id, pool_id);


--
-- Name: competition_pool_evidence uq_competition_pool_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_evidence
    ADD CONSTRAINT uq_competition_pool_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: competition_pool_evidence uq_competition_pool_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_evidence
    ADD CONSTRAINT uq_competition_pool_evidence_release_id UNIQUE (release_id, id);


--
-- Name: competition_pool_offerings uq_competition_pool_offerings_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_offerings
    ADD CONSTRAINT uq_competition_pool_offerings_release_external_key UNIQUE (release_id, external_key);


--
-- Name: competition_pool_offerings uq_competition_pool_offerings_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_offerings
    ADD CONSTRAINT uq_competition_pool_offerings_release_id UNIQUE (release_id, id);


--
-- Name: competition_pools uq_competition_pools_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pools
    ADD CONSTRAINT uq_competition_pools_release_external_key UNIQUE (release_id, external_key);


--
-- Name: competition_pools uq_competition_pools_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pools
    ADD CONSTRAINT uq_competition_pools_release_id UNIQUE (release_id, id);


--
-- Name: curriculum_evidence uq_curriculum_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_evidence
    ADD CONSTRAINT uq_curriculum_evidence_evidence_target UNIQUE (release_id, evidence_id, curriculum_item_id);


--
-- Name: curriculum_evidence uq_curriculum_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_evidence
    ADD CONSTRAINT uq_curriculum_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: curriculum_evidence uq_curriculum_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_evidence
    ADD CONSTRAINT uq_curriculum_evidence_release_id UNIQUE (release_id, id);


--
-- Name: curriculum_items uq_curriculum_items_plan_ordinal; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_items
    ADD CONSTRAINT uq_curriculum_items_plan_ordinal UNIQUE (release_id, study_plan_id, ordinal);


--
-- Name: curriculum_items uq_curriculum_items_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_items
    ADD CONSTRAINT uq_curriculum_items_release_external_key UNIQUE (release_id, external_key);


--
-- Name: curriculum_items uq_curriculum_items_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_items
    ADD CONSTRAINT uq_curriculum_items_release_id UNIQUE (release_id, id);


--
-- Name: data_releases uq_data_releases_bundle_mapper; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_releases
    ADD CONSTRAINT uq_data_releases_bundle_mapper UNIQUE (source_bundle_sha256, mapper_version);


--
-- Name: data_releases uq_data_releases_release_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_releases
    ADD CONSTRAINT uq_data_releases_release_key UNIQUE (release_key);


--
-- Name: department_evidence uq_department_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.department_evidence
    ADD CONSTRAINT uq_department_evidence_evidence_target UNIQUE (release_id, evidence_id, department_id);


--
-- Name: department_evidence uq_department_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.department_evidence
    ADD CONSTRAINT uq_department_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: department_evidence uq_department_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.department_evidence
    ADD CONSTRAINT uq_department_evidence_release_id UNIQUE (release_id, id);


--
-- Name: departments uq_departments_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.departments
    ADD CONSTRAINT uq_departments_release_external_key UNIQUE (release_id, external_key);


--
-- Name: departments uq_departments_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.departments
    ADD CONSTRAINT uq_departments_release_id UNIQUE (release_id, id);


--
-- Name: departments uq_departments_university_code; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.departments
    ADD CONSTRAINT uq_departments_university_code UNIQUE (release_id, university_id, official_code);


--
-- Name: direction_department_evidence uq_direction_department_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_department_evidence
    ADD CONSTRAINT uq_direction_department_evidence_evidence_target UNIQUE (release_id, evidence_id, direction_department_id);


--
-- Name: direction_department_evidence uq_direction_department_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_department_evidence
    ADD CONSTRAINT uq_direction_department_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: direction_department_evidence uq_direction_department_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_department_evidence
    ADD CONSTRAINT uq_direction_department_evidence_release_id UNIQUE (release_id, id);


--
-- Name: direction_departments uq_direction_departments_pair; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_departments
    ADD CONSTRAINT uq_direction_departments_pair UNIQUE (release_id, direction_id, department_id);


--
-- Name: direction_departments uq_direction_departments_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_departments
    ADD CONSTRAINT uq_direction_departments_release_external_key UNIQUE (release_id, external_key);


--
-- Name: direction_departments uq_direction_departments_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_departments
    ADD CONSTRAINT uq_direction_departments_release_id UNIQUE (release_id, id);


--
-- Name: direction_evidence uq_direction_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_evidence
    ADD CONSTRAINT uq_direction_evidence_evidence_target UNIQUE (release_id, evidence_id, direction_id);


--
-- Name: direction_evidence uq_direction_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_evidence
    ADD CONSTRAINT uq_direction_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: direction_evidence uq_direction_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_evidence
    ADD CONSTRAINT uq_direction_evidence_release_id UNIQUE (release_id, id);


--
-- Name: directions uq_directions_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.directions
    ADD CONSTRAINT uq_directions_release_external_key UNIQUE (release_id, external_key);


--
-- Name: directions uq_directions_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.directions
    ADD CONSTRAINT uq_directions_release_id UNIQUE (release_id, id);


--
-- Name: directions uq_directions_university_code; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.directions
    ADD CONSTRAINT uq_directions_university_code UNIQUE (release_id, university_id, code);


--
-- Name: educational_program_departments uq_educational_program_departments_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_program_departments
    ADD CONSTRAINT uq_educational_program_departments_release_external_key UNIQUE (release_id, external_key);


--
-- Name: educational_program_departments uq_educational_program_departments_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_program_departments
    ADD CONSTRAINT uq_educational_program_departments_release_id UNIQUE (release_id, id);


--
-- Name: educational_programs uq_educational_programs_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_programs
    ADD CONSTRAINT uq_educational_programs_release_external_key UNIQUE (release_id, external_key);


--
-- Name: educational_programs uq_educational_programs_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_programs
    ADD CONSTRAINT uq_educational_programs_release_id UNIQUE (release_id, id);


--
-- Name: exam_evidence uq_exam_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exam_evidence
    ADD CONSTRAINT uq_exam_evidence_evidence_target UNIQUE (release_id, evidence_id, exam_id);


--
-- Name: exam_evidence uq_exam_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exam_evidence
    ADD CONSTRAINT uq_exam_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: exam_evidence uq_exam_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exam_evidence
    ADD CONSTRAINT uq_exam_evidence_release_id UNIQUE (release_id, id);


--
-- Name: funding_type_evidence uq_funding_type_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_type_evidence
    ADD CONSTRAINT uq_funding_type_evidence_evidence_target UNIQUE (release_id, evidence_id, funding_type_id);


--
-- Name: funding_type_evidence uq_funding_type_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_type_evidence
    ADD CONSTRAINT uq_funding_type_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: funding_type_evidence uq_funding_type_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_type_evidence
    ADD CONSTRAINT uq_funding_type_evidence_release_id UNIQUE (release_id, id);


--
-- Name: funding_types uq_funding_types_release_code; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_types
    ADD CONSTRAINT uq_funding_types_release_code UNIQUE (release_id, code);


--
-- Name: funding_types uq_funding_types_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_types
    ADD CONSTRAINT uq_funding_types_release_external_key UNIQUE (release_id, external_key);


--
-- Name: funding_types uq_funding_types_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_types
    ADD CONSTRAINT uq_funding_types_release_id UNIQUE (release_id, id);


--
-- Name: historical_admission_statistics uq_historical_admission_statistics_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_admission_statistics
    ADD CONSTRAINT uq_historical_admission_statistics_release_external_key UNIQUE (release_id, external_key);


--
-- Name: historical_admission_statistics uq_historical_admission_statistics_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_admission_statistics
    ADD CONSTRAINT uq_historical_admission_statistics_release_id UNIQUE (release_id, id);


--
-- Name: historical_statistic_evidence uq_historical_statistic_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_statistic_evidence
    ADD CONSTRAINT uq_historical_statistic_evidence_evidence_target UNIQUE (release_id, evidence_id, statistic_id);


--
-- Name: historical_statistic_evidence uq_historical_statistic_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_statistic_evidence
    ADD CONSTRAINT uq_historical_statistic_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: historical_statistic_evidence uq_historical_statistic_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_statistic_evidence
    ADD CONSTRAINT uq_historical_statistic_evidence_release_id UNIQUE (release_id, id);


--
-- Name: individual_achievement_policies uq_individual_achievement_policies_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.individual_achievement_policies
    ADD CONSTRAINT uq_individual_achievement_policies_release_external_key UNIQUE (release_id, external_key);


--
-- Name: individual_achievement_policies uq_individual_achievement_policies_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.individual_achievement_policies
    ADD CONSTRAINT uq_individual_achievement_policies_release_id UNIQUE (release_id, id);


--
-- Name: manual_review_evidence uq_manual_review_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_evidence
    ADD CONSTRAINT uq_manual_review_evidence_evidence_target UNIQUE (release_id, evidence_id, manual_review_id);


--
-- Name: manual_review_evidence uq_manual_review_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_evidence
    ADD CONSTRAINT uq_manual_review_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: manual_review_evidence uq_manual_review_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_evidence
    ADD CONSTRAINT uq_manual_review_evidence_release_id UNIQUE (release_id, id);


--
-- Name: manual_review_items uq_manual_review_items_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_items
    ADD CONSTRAINT uq_manual_review_items_release_external_key UNIQUE (release_id, external_key);


--
-- Name: manual_review_items uq_manual_review_items_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_items
    ADD CONSTRAINT uq_manual_review_items_release_id UNIQUE (release_id, id);


--
-- Name: offering_evidence uq_offering_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_evidence
    ADD CONSTRAINT uq_offering_evidence_evidence_target UNIQUE (release_id, evidence_id, offering_id);


--
-- Name: offering_evidence uq_offering_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_evidence
    ADD CONSTRAINT uq_offering_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: offering_evidence uq_offering_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_evidence
    ADD CONSTRAINT uq_offering_evidence_release_id UNIQUE (release_id, id);


--
-- Name: offering_requirement_evidence uq_offering_requirement_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_evidence
    ADD CONSTRAINT uq_offering_requirement_evidence_evidence_target UNIQUE (release_id, evidence_id, link_id);


--
-- Name: offering_requirement_evidence uq_offering_requirement_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_evidence
    ADD CONSTRAINT uq_offering_requirement_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: offering_requirement_evidence uq_offering_requirement_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_evidence
    ADD CONSTRAINT uq_offering_requirement_evidence_release_id UNIQUE (release_id, id);


--
-- Name: offering_requirement_links uq_offering_requirement_links_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_links
    ADD CONSTRAINT uq_offering_requirement_links_release_external_key UNIQUE (release_id, external_key);


--
-- Name: offering_requirement_links uq_offering_requirement_links_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_links
    ADD CONSTRAINT uq_offering_requirement_links_release_id UNIQUE (release_id, id);


--
-- Name: offering_requirement_links uq_offering_requirement_pair; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_links
    ADD CONSTRAINT uq_offering_requirement_pair UNIQUE (release_id, offering_id, requirement_set_id);


--
-- Name: place_quota_assertions uq_place_quota_assertions_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_assertions
    ADD CONSTRAINT uq_place_quota_assertions_release_external_key UNIQUE (release_id, external_key);


--
-- Name: place_quota_assertions uq_place_quota_assertions_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_assertions
    ADD CONSTRAINT uq_place_quota_assertions_release_id UNIQUE (release_id, id);


--
-- Name: place_quota_evidence uq_place_quota_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_evidence
    ADD CONSTRAINT uq_place_quota_evidence_evidence_target UNIQUE (release_id, evidence_id, assertion_id);


--
-- Name: place_quota_evidence uq_place_quota_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_evidence
    ADD CONSTRAINT uq_place_quota_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: place_quota_evidence uq_place_quota_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_evidence
    ADD CONSTRAINT uq_place_quota_evidence_release_id UNIQUE (release_id, id);


--
-- Name: pool_offering_evidence uq_pool_offering_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pool_offering_evidence
    ADD CONSTRAINT uq_pool_offering_evidence_evidence_target UNIQUE (release_id, evidence_id, pool_offering_id);


--
-- Name: pool_offering_evidence uq_pool_offering_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pool_offering_evidence
    ADD CONSTRAINT uq_pool_offering_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: pool_offering_evidence uq_pool_offering_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pool_offering_evidence
    ADD CONSTRAINT uq_pool_offering_evidence_release_id UNIQUE (release_id, id);


--
-- Name: competition_pool_offerings uq_pool_offerings_pair; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_offerings
    ADD CONSTRAINT uq_pool_offerings_pair UNIQUE (release_id, pool_id, offering_id);


--
-- Name: program_department_evidence uq_program_department_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_department_evidence
    ADD CONSTRAINT uq_program_department_evidence_evidence_target UNIQUE (release_id, evidence_id, program_department_id);


--
-- Name: program_department_evidence uq_program_department_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_department_evidence
    ADD CONSTRAINT uq_program_department_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: program_department_evidence uq_program_department_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_department_evidence
    ADD CONSTRAINT uq_program_department_evidence_release_id UNIQUE (release_id, id);


--
-- Name: educational_program_departments uq_program_departments_pair; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_program_departments
    ADD CONSTRAINT uq_program_departments_pair UNIQUE (release_id, program_id, department_id);


--
-- Name: program_evidence uq_program_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_evidence
    ADD CONSTRAINT uq_program_evidence_evidence_target UNIQUE (release_id, evidence_id, program_id);


--
-- Name: program_evidence uq_program_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_evidence
    ADD CONSTRAINT uq_program_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: program_evidence uq_program_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_evidence
    ADD CONSTRAINT uq_program_evidence_release_id UNIQUE (release_id, id);


--
-- Name: program_offerings uq_program_offerings_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_offerings
    ADD CONSTRAINT uq_program_offerings_release_external_key UNIQUE (release_id, external_key);


--
-- Name: program_offerings uq_program_offerings_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_offerings
    ADD CONSTRAINT uq_program_offerings_release_id UNIQUE (release_id, id);


--
-- Name: quota_type_evidence uq_quota_type_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_type_evidence
    ADD CONSTRAINT uq_quota_type_evidence_evidence_target UNIQUE (release_id, evidence_id, quota_type_id);


--
-- Name: quota_type_evidence uq_quota_type_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_type_evidence
    ADD CONSTRAINT uq_quota_type_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: quota_type_evidence uq_quota_type_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_type_evidence
    ADD CONSTRAINT uq_quota_type_evidence_release_id UNIQUE (release_id, id);


--
-- Name: quota_types uq_quota_types_release_code; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_types
    ADD CONSTRAINT uq_quota_types_release_code UNIQUE (release_id, code);


--
-- Name: quota_types uq_quota_types_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_types
    ADD CONSTRAINT uq_quota_types_release_external_key UNIQUE (release_id, external_key);


--
-- Name: quota_types uq_quota_types_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_types
    ADD CONSTRAINT uq_quota_types_release_id UNIQUE (release_id, id);


--
-- Name: requirement_node_evidence uq_requirement_node_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_node_evidence
    ADD CONSTRAINT uq_requirement_node_evidence_evidence_target UNIQUE (release_id, evidence_id, requirement_node_id);


--
-- Name: requirement_node_evidence uq_requirement_node_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_node_evidence
    ADD CONSTRAINT uq_requirement_node_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: requirement_node_evidence uq_requirement_node_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_node_evidence
    ADD CONSTRAINT uq_requirement_node_evidence_release_id UNIQUE (release_id, id);


--
-- Name: admission_requirement_nodes uq_requirement_nodes_set_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT uq_requirement_nodes_set_id UNIQUE (release_id, requirement_set_id, id);


--
-- Name: admission_requirement_nodes uq_requirement_nodes_set_path; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT uq_requirement_nodes_set_path UNIQUE (release_id, requirement_set_id, path_key);


--
-- Name: admission_requirement_nodes uq_requirement_nodes_sibling_order; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT uq_requirement_nodes_sibling_order UNIQUE (release_id, requirement_set_id, parent_id, ordinal);


--
-- Name: requirement_set_evidence uq_requirement_set_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_set_evidence
    ADD CONSTRAINT uq_requirement_set_evidence_evidence_target UNIQUE (release_id, evidence_id, requirement_set_id);


--
-- Name: requirement_set_evidence uq_requirement_set_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_set_evidence
    ADD CONSTRAINT uq_requirement_set_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: requirement_set_evidence uq_requirement_set_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_set_evidence
    ADD CONSTRAINT uq_requirement_set_evidence_release_id UNIQUE (release_id, id);


--
-- Name: rule_pack_versions uq_rule_pack_versions_pack_scope_version; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_pack_versions
    ADD CONSTRAINT uq_rule_pack_versions_pack_scope_version UNIQUE (rule_pack_id, scope_id, version);


--
-- Name: rule_packs uq_rule_packs_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_packs
    ADD CONSTRAINT uq_rule_packs_external_key UNIQUE (external_key);


--
-- Name: rule_scopes uq_rule_scopes_exact_axes; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_scopes
    ADD CONSTRAINT uq_rule_scopes_exact_axes UNIQUE NULLS NOT DISTINCT (university_key, campaign_year, education_level_code, audience_code, surface_code);


--
-- Name: rule_scopes uq_rule_scopes_scope_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_scopes
    ADD CONSTRAINT uq_rule_scopes_scope_key UNIQUE (scope_key);


--
-- Name: source_artifacts uq_source_artifacts_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_artifacts
    ADD CONSTRAINT uq_source_artifacts_release_external_key UNIQUE (release_id, external_key);


--
-- Name: source_artifacts uq_source_artifacts_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_artifacts
    ADD CONSTRAINT uq_source_artifacts_release_id UNIQUE (release_id, id);


--
-- Name: source_evidence uq_source_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_evidence
    ADD CONSTRAINT uq_source_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: source_evidence uq_source_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_evidence
    ADD CONSTRAINT uq_source_evidence_release_id UNIQUE (release_id, id);


--
-- Name: source_observations uq_source_observations_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_observations
    ADD CONSTRAINT uq_source_observations_release_external_key UNIQUE (release_id, external_key);


--
-- Name: source_observations uq_source_observations_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_observations
    ADD CONSTRAINT uq_source_observations_release_id UNIQUE (release_id, id);


--
-- Name: source_relationship_evidence uq_source_relationship_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationship_evidence
    ADD CONSTRAINT uq_source_relationship_evidence_evidence_target UNIQUE (release_id, evidence_id, relationship_id);


--
-- Name: source_relationship_evidence uq_source_relationship_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationship_evidence
    ADD CONSTRAINT uq_source_relationship_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: source_relationship_evidence uq_source_relationship_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationship_evidence
    ADD CONSTRAINT uq_source_relationship_evidence_release_id UNIQUE (release_id, id);


--
-- Name: source_relationships uq_source_relationships_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationships
    ADD CONSTRAINT uq_source_relationships_release_external_key UNIQUE (release_id, external_key);


--
-- Name: source_relationships uq_source_relationships_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationships
    ADD CONSTRAINT uq_source_relationships_release_id UNIQUE (release_id, id);


--
-- Name: study_plan_evidence uq_study_plan_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plan_evidence
    ADD CONSTRAINT uq_study_plan_evidence_evidence_target UNIQUE (release_id, evidence_id, study_plan_id);


--
-- Name: study_plan_evidence uq_study_plan_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plan_evidence
    ADD CONSTRAINT uq_study_plan_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: study_plan_evidence uq_study_plan_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plan_evidence
    ADD CONSTRAINT uq_study_plan_evidence_release_id UNIQUE (release_id, id);


--
-- Name: study_plans uq_study_plans_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plans
    ADD CONSTRAINT uq_study_plans_release_external_key UNIQUE (release_id, external_key);


--
-- Name: study_plans uq_study_plans_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plans
    ADD CONSTRAINT uq_study_plans_release_id UNIQUE (release_id, id);


--
-- Name: subject_classification_runs uq_subject_classification_run_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classification_runs
    ADD CONSTRAINT uq_subject_classification_run_key UNIQUE (release_id, external_key);


--
-- Name: subject_classification_runs uq_subject_classification_run_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classification_runs
    ADD CONSTRAINT uq_subject_classification_run_release_id UNIQUE (release_id, id);


--
-- Name: subject_classifications uq_subject_classifications_run_course; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classifications
    ADD CONSTRAINT uq_subject_classifications_run_course UNIQUE (run_id, catalog_course_id);


--
-- Name: subject_classifications uq_subject_classifications_run_item; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classifications
    ADD CONSTRAINT uq_subject_classifications_run_item UNIQUE (run_id, curriculum_item_id);


--
-- Name: subject_taxonomy_categories uq_subject_taxonomy_ordinal; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_taxonomy_categories
    ADD CONSTRAINT uq_subject_taxonomy_ordinal UNIQUE (taxonomy_key, taxonomy_version, ordinal);


--
-- Name: tuition_assertions uq_tuition_assertions_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_assertions
    ADD CONSTRAINT uq_tuition_assertions_release_external_key UNIQUE (release_id, external_key);


--
-- Name: tuition_assertions uq_tuition_assertions_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_assertions
    ADD CONSTRAINT uq_tuition_assertions_release_id UNIQUE (release_id, id);


--
-- Name: tuition_evidence uq_tuition_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_evidence
    ADD CONSTRAINT uq_tuition_evidence_evidence_target UNIQUE (release_id, evidence_id, tuition_assertion_id);


--
-- Name: tuition_evidence uq_tuition_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_evidence
    ADD CONSTRAINT uq_tuition_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: tuition_evidence uq_tuition_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_evidence
    ADD CONSTRAINT uq_tuition_evidence_release_id UNIQUE (release_id, id);


--
-- Name: universities uq_universities_release_code; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.universities
    ADD CONSTRAINT uq_universities_release_code UNIQUE (release_id, official_code);


--
-- Name: universities uq_universities_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.universities
    ADD CONSTRAINT uq_universities_release_external_key UNIQUE (release_id, external_key);


--
-- Name: universities uq_universities_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.universities
    ADD CONSTRAINT uq_universities_release_id UNIQUE (release_id, id);


--
-- Name: university_evidence uq_university_evidence_evidence_target; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.university_evidence
    ADD CONSTRAINT uq_university_evidence_evidence_target UNIQUE (release_id, evidence_id, university_id);


--
-- Name: university_evidence uq_university_evidence_release_external_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.university_evidence
    ADD CONSTRAINT uq_university_evidence_release_external_key UNIQUE (release_id, external_key);


--
-- Name: university_evidence uq_university_evidence_release_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.university_evidence
    ADD CONSTRAINT uq_university_evidence_release_id UNIQUE (release_id, id);


--
-- Name: ix_achievement_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_achievement_evidence_release_target ON public.achievement_evidence USING btree (release_id, achievement_policy_id);


--
-- Name: ix_achievement_policies_release_campaign; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_achievement_policies_release_campaign ON public.individual_achievement_policies USING btree (release_id, campaign_id);


--
-- Name: ix_admission_campaigns_release_year; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_admission_campaigns_release_year ON public.admission_campaigns USING btree (release_id, year);


--
-- Name: ix_admission_document_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_admission_document_evidence_release_target ON public.admission_document_evidence USING btree (release_id, document_id);


--
-- Name: ix_admission_document_page_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_admission_document_page_evidence_release_target ON public.admission_document_page_evidence USING btree (release_id, page_id);


--
-- Name: ix_admission_document_pages_release_document; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_admission_document_pages_release_document ON public.admission_document_pages USING btree (release_id, document_id_fk);


--
-- Name: ix_admission_documents_release_scope; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_admission_documents_release_scope ON public.admission_documents USING btree (release_id, scope_tag);


--
-- Name: ix_admission_result_source_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_admission_result_source_evidence_release_target ON public.admission_result_source_evidence USING btree (release_id, result_source_id);


--
-- Name: ix_admission_result_sources_release_stored; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_admission_result_sources_release_stored ON public.admission_result_sources USING btree (release_id, stored);


--
-- Name: ix_admission_statistic_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_admission_statistic_evidence_release_target ON public.admission_statistic_evidence USING btree (release_id, statistic_id);


--
-- Name: ix_admission_statistics_release_year; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_admission_statistics_release_year ON public.admission_statistics USING btree (release_id, admission_year);


--
-- Name: ix_calendar_event_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_calendar_event_evidence_release_target ON public.calendar_event_evidence USING btree (release_id, calendar_event_id);


--
-- Name: ix_campaign_calendar_events_release_campaign; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_campaign_calendar_events_release_campaign ON public.campaign_calendar_events USING btree (release_id, campaign_id);


--
-- Name: ix_campaign_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_campaign_evidence_release_target ON public.campaign_evidence USING btree (release_id, campaign_id);


--
-- Name: ix_catalog_course_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_catalog_course_evidence_release_target ON public.catalog_course_evidence USING btree (release_id, course_id);


--
-- Name: ix_catalog_courses_release_program; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_catalog_courses_release_program ON public.catalog_courses USING btree (release_id, program_id);


--
-- Name: ix_competition_pool_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_competition_pool_evidence_release_target ON public.competition_pool_evidence USING btree (release_id, pool_id);


--
-- Name: ix_competition_pools_release_campaign; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_competition_pools_release_campaign ON public.competition_pools USING btree (release_id, campaign_id);


--
-- Name: ix_competition_pools_release_direction; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_competition_pools_release_direction ON public.competition_pools USING btree (release_id, direction_id);


--
-- Name: ix_curriculum_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_curriculum_evidence_release_target ON public.curriculum_evidence USING btree (release_id, curriculum_item_id);


--
-- Name: ix_curriculum_items_release_plan_ordinal; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_curriculum_items_release_plan_ordinal ON public.curriculum_items USING btree (release_id, study_plan_id, ordinal);


--
-- Name: ix_department_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_department_evidence_release_target ON public.department_evidence USING btree (release_id, department_id);


--
-- Name: ix_departments_release_code; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_departments_release_code ON public.departments USING btree (release_id, official_code);


--
-- Name: ix_direction_department_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_direction_department_evidence_release_target ON public.direction_department_evidence USING btree (release_id, direction_department_id);


--
-- Name: ix_direction_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_direction_evidence_release_target ON public.direction_evidence USING btree (release_id, direction_id);


--
-- Name: ix_directions_release_code; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_directions_release_code ON public.directions USING btree (release_id, code);


--
-- Name: ix_educational_programs_release_code; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_educational_programs_release_code ON public.educational_programs USING btree (release_id, code);


--
-- Name: ix_exam_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_exam_evidence_release_target ON public.exam_evidence USING btree (release_id, exam_id);


--
-- Name: ix_funding_type_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_funding_type_evidence_release_target ON public.funding_type_evidence USING btree (release_id, funding_type_id);


--
-- Name: ix_historical_statistic_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_historical_statistic_evidence_release_target ON public.historical_statistic_evidence USING btree (release_id, statistic_id);


--
-- Name: ix_historical_statistics_release_year; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_historical_statistics_release_year ON public.historical_admission_statistics USING btree (release_id, admission_year);


--
-- Name: ix_import_batches_status_started_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_import_batches_status_started_at ON public.import_batches USING btree (status, started_at);


--
-- Name: ix_manual_review_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_manual_review_evidence_release_target ON public.manual_review_evidence USING btree (release_id, manual_review_id);


--
-- Name: ix_manual_review_items_release_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_manual_review_items_release_status ON public.manual_review_items USING btree (release_id, status);


--
-- Name: ix_migration_audit_revision_applied_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_migration_audit_revision_applied_at ON public.migration_audit USING btree (migration_revision, applied_at);


--
-- Name: ix_offering_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_offering_evidence_release_target ON public.offering_evidence USING btree (release_id, offering_id);


--
-- Name: ix_offering_requirement_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_offering_requirement_evidence_release_target ON public.offering_requirement_evidence USING btree (release_id, link_id);


--
-- Name: ix_place_quota_assertions_release_campaign; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_place_quota_assertions_release_campaign ON public.place_quota_assertions USING btree (release_id, campaign_id);


--
-- Name: ix_place_quota_assertions_release_pool; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_place_quota_assertions_release_pool ON public.place_quota_assertions USING btree (release_id, pool_id);


--
-- Name: ix_place_quota_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_place_quota_evidence_release_target ON public.place_quota_evidence USING btree (release_id, assertion_id);


--
-- Name: ix_pool_offering_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_pool_offering_evidence_release_target ON public.pool_offering_evidence USING btree (release_id, pool_offering_id);


--
-- Name: ix_program_department_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_program_department_evidence_release_target ON public.program_department_evidence USING btree (release_id, program_department_id);


--
-- Name: ix_program_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_program_evidence_release_target ON public.program_evidence USING btree (release_id, program_id);


--
-- Name: ix_program_offerings_release_campaign; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_program_offerings_release_campaign ON public.program_offerings USING btree (release_id, campaign_id);


--
-- Name: ix_program_offerings_release_direction; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_program_offerings_release_direction ON public.program_offerings USING btree (release_id, direction_id);


--
-- Name: ix_quota_type_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_quota_type_evidence_release_target ON public.quota_type_evidence USING btree (release_id, quota_type_id);


--
-- Name: ix_requirement_node_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_requirement_node_evidence_release_target ON public.requirement_node_evidence USING btree (release_id, requirement_node_id);


--
-- Name: ix_requirement_nodes_release_set_parent; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_requirement_nodes_release_set_parent ON public.admission_requirement_nodes USING btree (release_id, requirement_set_id, parent_id);


--
-- Name: ix_requirement_set_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_requirement_set_evidence_release_target ON public.requirement_set_evidence USING btree (release_id, requirement_set_id);


--
-- Name: ix_requirement_sets_release_campaign; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_requirement_sets_release_campaign ON public.admission_requirement_sets USING btree (release_id, campaign_id);


--
-- Name: ix_rule_pack_versions_scope_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_rule_pack_versions_scope_status ON public.rule_pack_versions USING btree (scope_id, status);


--
-- Name: ix_source_artifacts_release_storage_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_source_artifacts_release_storage_status ON public.source_artifacts USING btree (release_id, storage_status);


--
-- Name: ix_source_evidence_release_artifact; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_source_evidence_release_artifact ON public.source_evidence USING btree (release_id, source_artifact_id);


--
-- Name: ix_source_observations_release_dataset; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_source_observations_release_dataset ON public.source_observations USING btree (release_id, dataset_name);


--
-- Name: ix_source_relationship_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_source_relationship_evidence_release_target ON public.source_relationship_evidence USING btree (release_id, relationship_id);


--
-- Name: ix_source_relationships_release_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_source_relationships_release_type ON public.source_relationships USING btree (release_id, relation_type);


--
-- Name: ix_study_plan_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_study_plan_evidence_release_target ON public.study_plan_evidence USING btree (release_id, study_plan_id);


--
-- Name: ix_study_plans_release_program; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_study_plans_release_program ON public.study_plans USING btree (release_id, program_id);


--
-- Name: ix_subject_classification_runs_release_created; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_subject_classification_runs_release_created ON public.subject_classification_runs USING btree (release_id, created_at);


--
-- Name: ix_subject_classifications_release_course; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_subject_classifications_release_course ON public.subject_classifications USING btree (release_id, catalog_course_id);


--
-- Name: ix_subject_classifications_release_item; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_subject_classifications_release_item ON public.subject_classifications USING btree (release_id, curriculum_item_id);


--
-- Name: ix_subject_classifications_run; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_subject_classifications_run ON public.subject_classifications USING btree (run_id, category_code);


--
-- Name: ix_tuition_assertions_release_direction; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_tuition_assertions_release_direction ON public.tuition_assertions USING btree (release_id, direction_id);


--
-- Name: ix_tuition_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_tuition_evidence_release_target ON public.tuition_evidence USING btree (release_id, tuition_assertion_id);


--
-- Name: ix_university_evidence_release_target; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_university_evidence_release_target ON public.university_evidence USING btree (release_id, university_id);


--
-- Name: uq_requirement_nodes_single_root; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_requirement_nodes_single_root ON public.admission_requirement_nodes USING btree (release_id, requirement_set_id) WHERE (parent_id IS NULL);


--
-- Name: data_releases trg_active_release_cannot_be_invalidated; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_active_release_cannot_be_invalidated BEFORE UPDATE OF status, reconciliation_status ON public.data_releases FOR EACH ROW EXECUTE FUNCTION public.academic_data_guard_active_release_state();


--
-- Name: active_data_release trg_active_release_must_be_reconciled; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_active_release_must_be_reconciled BEFORE INSERT OR UPDATE OF release_id ON public.active_data_release FOR EACH ROW EXECUTE FUNCTION public.academic_data_guard_active_release_state();


--
-- Name: admission_requirement_sets trg_admission_requirement_sets_committed_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_admission_requirement_sets_committed_immutable BEFORE INSERT OR DELETE OR UPDATE ON public.admission_requirement_sets FOR EACH ROW EXECUTE FUNCTION public.academic_data_guard_committed_fact();


--
-- Name: admission_statistics trg_admission_statistics_committed_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_admission_statistics_committed_immutable BEFORE INSERT OR DELETE OR UPDATE ON public.admission_statistics FOR EACH ROW EXECUTE FUNCTION public.academic_data_guard_committed_fact();


--
-- Name: competition_pools trg_competition_pools_committed_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_competition_pools_committed_immutable BEFORE INSERT OR DELETE OR UPDATE ON public.competition_pools FOR EACH ROW EXECUTE FUNCTION public.academic_data_guard_committed_fact();


--
-- Name: historical_admission_statistics trg_historical_admission_statistics_committed_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_historical_admission_statistics_committed_immutable BEFORE INSERT OR DELETE OR UPDATE ON public.historical_admission_statistics FOR EACH ROW EXECUTE FUNCTION public.academic_data_guard_committed_fact();


--
-- Name: individual_achievement_policies trg_individual_achievement_policies_committed_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_individual_achievement_policies_committed_immutable BEFORE INSERT OR DELETE OR UPDATE ON public.individual_achievement_policies FOR EACH ROW EXECUTE FUNCTION public.academic_data_guard_committed_fact();


--
-- Name: place_quota_assertions trg_place_quota_assertions_committed_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_place_quota_assertions_committed_immutable BEFORE INSERT OR DELETE OR UPDATE ON public.place_quota_assertions FOR EACH ROW EXECUTE FUNCTION public.academic_data_guard_committed_fact();


--
-- Name: subject_classification_runs trg_subject_classification_runs_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_subject_classification_runs_append_only BEFORE DELETE OR UPDATE ON public.subject_classification_runs FOR EACH ROW EXECUTE FUNCTION public.academic_data_reject_subject_classification_mutation();


--
-- Name: subject_classifications trg_subject_classifications_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_subject_classifications_append_only BEFORE DELETE OR UPDATE ON public.subject_classifications FOR EACH ROW EXECUTE FUNCTION public.academic_data_reject_subject_classification_mutation();


--
-- Name: subject_taxonomies trg_subject_taxonomies_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_subject_taxonomies_append_only BEFORE INSERT OR DELETE OR UPDATE ON public.subject_taxonomies FOR EACH ROW EXECUTE FUNCTION public.academic_data_reject_subject_classification_mutation();


--
-- Name: subject_taxonomy_categories trg_subject_taxonomy_categories_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_subject_taxonomy_categories_append_only BEFORE INSERT OR DELETE OR UPDATE ON public.subject_taxonomy_categories FOR EACH ROW EXECUTE FUNCTION public.academic_data_reject_subject_classification_mutation();


--
-- Name: tuition_assertions trg_tuition_assertions_committed_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_tuition_assertions_committed_immutable BEFORE INSERT OR DELETE OR UPDATE ON public.tuition_assertions FOR EACH ROW EXECUTE FUNCTION public.academic_data_guard_committed_fact();


--
-- Name: achievement_evidence fk_achievement_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.achievement_evidence
    ADD CONSTRAINT fk_achievement_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: achievement_evidence fk_achievement_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.achievement_evidence
    ADD CONSTRAINT fk_achievement_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: achievement_evidence fk_achievement_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.achievement_evidence
    ADD CONSTRAINT fk_achievement_evidence_target_release FOREIGN KEY (release_id, achievement_policy_id) REFERENCES public.individual_achievement_policies(release_id, id) ON DELETE CASCADE;


--
-- Name: individual_achievement_policies fk_achievement_policies_campaign_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.individual_achievement_policies
    ADD CONSTRAINT fk_achievement_policies_campaign_release FOREIGN KEY (release_id, campaign_id) REFERENCES public.admission_campaigns(release_id, id) ON DELETE CASCADE;


--
-- Name: active_data_release fk_active_data_release_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_data_release
    ADD CONSTRAINT fk_active_data_release_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE RESTRICT;


--
-- Name: admission_campaigns fk_admission_campaigns_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_campaigns
    ADD CONSTRAINT fk_admission_campaigns_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_campaigns fk_admission_campaigns_university_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_campaigns
    ADD CONSTRAINT fk_admission_campaigns_university_release FOREIGN KEY (release_id, university_id) REFERENCES public.universities(release_id, id) ON DELETE RESTRICT;


--
-- Name: admission_document_evidence fk_admission_document_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_evidence
    ADD CONSTRAINT fk_admission_document_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_document_evidence fk_admission_document_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_evidence
    ADD CONSTRAINT fk_admission_document_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_document_evidence fk_admission_document_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_evidence
    ADD CONSTRAINT fk_admission_document_evidence_target_release FOREIGN KEY (release_id, document_id) REFERENCES public.admission_documents(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_document_page_evidence fk_admission_document_page_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_page_evidence
    ADD CONSTRAINT fk_admission_document_page_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_document_page_evidence fk_admission_document_page_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_page_evidence
    ADD CONSTRAINT fk_admission_document_page_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_document_page_evidence fk_admission_document_page_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_page_evidence
    ADD CONSTRAINT fk_admission_document_page_evidence_target_release FOREIGN KEY (release_id, page_id) REFERENCES public.admission_document_pages(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_document_pages fk_admission_document_pages_document_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_pages
    ADD CONSTRAINT fk_admission_document_pages_document_release FOREIGN KEY (release_id, document_id_fk) REFERENCES public.admission_documents(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_document_pages fk_admission_document_pages_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_document_pages
    ADD CONSTRAINT fk_admission_document_pages_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_documents fk_admission_documents_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_documents
    ADD CONSTRAINT fk_admission_documents_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_exams fk_admission_exams_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_exams
    ADD CONSTRAINT fk_admission_exams_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_requirement_nodes fk_admission_requirement_nodes_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT fk_admission_requirement_nodes_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_requirement_sets fk_admission_requirement_sets_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_sets
    ADD CONSTRAINT fk_admission_requirement_sets_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_result_source_evidence fk_admission_result_source_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_source_evidence
    ADD CONSTRAINT fk_admission_result_source_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_result_source_evidence fk_admission_result_source_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_source_evidence
    ADD CONSTRAINT fk_admission_result_source_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_result_source_evidence fk_admission_result_source_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_source_evidence
    ADD CONSTRAINT fk_admission_result_source_evidence_target_release FOREIGN KEY (release_id, result_source_id) REFERENCES public.admission_result_sources(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_result_sources fk_admission_result_sources_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_result_sources
    ADD CONSTRAINT fk_admission_result_sources_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_statistic_evidence fk_admission_statistic_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistic_evidence
    ADD CONSTRAINT fk_admission_statistic_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_statistic_evidence fk_admission_statistic_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistic_evidence
    ADD CONSTRAINT fk_admission_statistic_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: admission_statistic_evidence fk_admission_statistic_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistic_evidence
    ADD CONSTRAINT fk_admission_statistic_evidence_target_release FOREIGN KEY (release_id, statistic_id) REFERENCES public.admission_statistics(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_statistics fk_admission_statistics_direction_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistics
    ADD CONSTRAINT fk_admission_statistics_direction_release FOREIGN KEY (release_id, direction_id) REFERENCES public.directions(release_id, id) ON DELETE RESTRICT;


--
-- Name: admission_statistics fk_admission_statistics_funding_type_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistics
    ADD CONSTRAINT fk_admission_statistics_funding_type_release FOREIGN KEY (release_id, funding_type_id) REFERENCES public.funding_types(release_id, id) ON DELETE RESTRICT;


--
-- Name: admission_statistics fk_admission_statistics_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_statistics
    ADD CONSTRAINT fk_admission_statistics_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: calendar_event_evidence fk_calendar_event_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.calendar_event_evidence
    ADD CONSTRAINT fk_calendar_event_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: calendar_event_evidence fk_calendar_event_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.calendar_event_evidence
    ADD CONSTRAINT fk_calendar_event_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: calendar_event_evidence fk_calendar_event_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.calendar_event_evidence
    ADD CONSTRAINT fk_calendar_event_evidence_target_release FOREIGN KEY (release_id, calendar_event_id) REFERENCES public.campaign_calendar_events(release_id, id) ON DELETE CASCADE;


--
-- Name: campaign_calendar_events fk_campaign_calendar_events_campaign_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_calendar_events
    ADD CONSTRAINT fk_campaign_calendar_events_campaign_release FOREIGN KEY (release_id, campaign_id) REFERENCES public.admission_campaigns(release_id, id) ON DELETE CASCADE;


--
-- Name: campaign_calendar_events fk_campaign_calendar_events_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_calendar_events
    ADD CONSTRAINT fk_campaign_calendar_events_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: campaign_evidence fk_campaign_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_evidence
    ADD CONSTRAINT fk_campaign_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: campaign_evidence fk_campaign_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_evidence
    ADD CONSTRAINT fk_campaign_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: campaign_evidence fk_campaign_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campaign_evidence
    ADD CONSTRAINT fk_campaign_evidence_target_release FOREIGN KEY (release_id, campaign_id) REFERENCES public.admission_campaigns(release_id, id) ON DELETE CASCADE;


--
-- Name: catalog_course_evidence fk_catalog_course_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_course_evidence
    ADD CONSTRAINT fk_catalog_course_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: catalog_course_evidence fk_catalog_course_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_course_evidence
    ADD CONSTRAINT fk_catalog_course_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: catalog_course_evidence fk_catalog_course_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_course_evidence
    ADD CONSTRAINT fk_catalog_course_evidence_target_release FOREIGN KEY (release_id, course_id) REFERENCES public.catalog_courses(release_id, id) ON DELETE CASCADE;


--
-- Name: catalog_courses fk_catalog_courses_program_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_courses
    ADD CONSTRAINT fk_catalog_courses_program_release FOREIGN KEY (release_id, program_id) REFERENCES public.educational_programs(release_id, id) ON DELETE CASCADE;


--
-- Name: catalog_courses fk_catalog_courses_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_courses
    ADD CONSTRAINT fk_catalog_courses_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: competition_pool_evidence fk_competition_pool_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_evidence
    ADD CONSTRAINT fk_competition_pool_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: competition_pool_evidence fk_competition_pool_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_evidence
    ADD CONSTRAINT fk_competition_pool_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: competition_pool_evidence fk_competition_pool_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_evidence
    ADD CONSTRAINT fk_competition_pool_evidence_target_release FOREIGN KEY (release_id, pool_id) REFERENCES public.competition_pools(release_id, id) ON DELETE CASCADE;


--
-- Name: competition_pool_offerings fk_competition_pool_offerings_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_offerings
    ADD CONSTRAINT fk_competition_pool_offerings_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: competition_pools fk_competition_pools_campaign_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pools
    ADD CONSTRAINT fk_competition_pools_campaign_release FOREIGN KEY (release_id, campaign_id) REFERENCES public.admission_campaigns(release_id, id) ON DELETE CASCADE;


--
-- Name: competition_pools fk_competition_pools_department_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pools
    ADD CONSTRAINT fk_competition_pools_department_release FOREIGN KEY (release_id, department_id) REFERENCES public.departments(release_id, id) ON DELETE RESTRICT;


--
-- Name: competition_pools fk_competition_pools_direction_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pools
    ADD CONSTRAINT fk_competition_pools_direction_release FOREIGN KEY (release_id, direction_id) REFERENCES public.directions(release_id, id) ON DELETE RESTRICT;


--
-- Name: competition_pools fk_competition_pools_funding_type_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pools
    ADD CONSTRAINT fk_competition_pools_funding_type_release FOREIGN KEY (release_id, funding_type_id) REFERENCES public.funding_types(release_id, id) ON DELETE RESTRICT;


--
-- Name: competition_pools fk_competition_pools_quota_type_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pools
    ADD CONSTRAINT fk_competition_pools_quota_type_release FOREIGN KEY (release_id, quota_type_id) REFERENCES public.quota_types(release_id, id) ON DELETE RESTRICT;


--
-- Name: competition_pools fk_competition_pools_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pools
    ADD CONSTRAINT fk_competition_pools_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: curriculum_evidence fk_curriculum_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_evidence
    ADD CONSTRAINT fk_curriculum_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: curriculum_evidence fk_curriculum_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_evidence
    ADD CONSTRAINT fk_curriculum_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: curriculum_evidence fk_curriculum_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_evidence
    ADD CONSTRAINT fk_curriculum_evidence_target_release FOREIGN KEY (release_id, curriculum_item_id) REFERENCES public.curriculum_items(release_id, id) ON DELETE CASCADE;


--
-- Name: curriculum_items fk_curriculum_items_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_items
    ADD CONSTRAINT fk_curriculum_items_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: curriculum_items fk_curriculum_items_study_plan_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.curriculum_items
    ADD CONSTRAINT fk_curriculum_items_study_plan_release FOREIGN KEY (release_id, study_plan_id) REFERENCES public.study_plans(release_id, id) ON DELETE CASCADE;


--
-- Name: data_releases fk_data_releases_batch_id_import_batches; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_releases
    ADD CONSTRAINT fk_data_releases_batch_id_import_batches FOREIGN KEY (batch_id) REFERENCES public.import_batches(id) ON DELETE RESTRICT;


--
-- Name: department_evidence fk_department_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.department_evidence
    ADD CONSTRAINT fk_department_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: department_evidence fk_department_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.department_evidence
    ADD CONSTRAINT fk_department_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: department_evidence fk_department_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.department_evidence
    ADD CONSTRAINT fk_department_evidence_target_release FOREIGN KEY (release_id, department_id) REFERENCES public.departments(release_id, id) ON DELETE CASCADE;


--
-- Name: departments fk_departments_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.departments
    ADD CONSTRAINT fk_departments_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: departments fk_departments_university_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.departments
    ADD CONSTRAINT fk_departments_university_release FOREIGN KEY (release_id, university_id) REFERENCES public.universities(release_id, id) ON DELETE RESTRICT;


--
-- Name: direction_department_evidence fk_direction_department_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_department_evidence
    ADD CONSTRAINT fk_direction_department_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: direction_department_evidence fk_direction_department_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_department_evidence
    ADD CONSTRAINT fk_direction_department_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: direction_department_evidence fk_direction_department_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_department_evidence
    ADD CONSTRAINT fk_direction_department_evidence_target_release FOREIGN KEY (release_id, direction_department_id) REFERENCES public.direction_departments(release_id, id) ON DELETE CASCADE;


--
-- Name: direction_departments fk_direction_departments_department_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_departments
    ADD CONSTRAINT fk_direction_departments_department_release FOREIGN KEY (release_id, department_id) REFERENCES public.departments(release_id, id) ON DELETE RESTRICT;


--
-- Name: direction_departments fk_direction_departments_direction_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_departments
    ADD CONSTRAINT fk_direction_departments_direction_release FOREIGN KEY (release_id, direction_id) REFERENCES public.directions(release_id, id) ON DELETE CASCADE;


--
-- Name: direction_departments fk_direction_departments_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_departments
    ADD CONSTRAINT fk_direction_departments_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: direction_evidence fk_direction_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_evidence
    ADD CONSTRAINT fk_direction_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: direction_evidence fk_direction_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_evidence
    ADD CONSTRAINT fk_direction_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: direction_evidence fk_direction_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direction_evidence
    ADD CONSTRAINT fk_direction_evidence_target_release FOREIGN KEY (release_id, direction_id) REFERENCES public.directions(release_id, id) ON DELETE CASCADE;


--
-- Name: directions fk_directions_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.directions
    ADD CONSTRAINT fk_directions_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: directions fk_directions_university_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.directions
    ADD CONSTRAINT fk_directions_university_release FOREIGN KEY (release_id, university_id) REFERENCES public.universities(release_id, id) ON DELETE RESTRICT;


--
-- Name: educational_program_departments fk_educational_program_departments_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_program_departments
    ADD CONSTRAINT fk_educational_program_departments_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: educational_programs fk_educational_programs_direction_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_programs
    ADD CONSTRAINT fk_educational_programs_direction_release FOREIGN KEY (release_id, direction_id) REFERENCES public.directions(release_id, id) ON DELETE RESTRICT;


--
-- Name: educational_programs fk_educational_programs_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_programs
    ADD CONSTRAINT fk_educational_programs_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: exam_evidence fk_exam_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exam_evidence
    ADD CONSTRAINT fk_exam_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: exam_evidence fk_exam_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exam_evidence
    ADD CONSTRAINT fk_exam_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: exam_evidence fk_exam_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exam_evidence
    ADD CONSTRAINT fk_exam_evidence_target_release FOREIGN KEY (release_id, exam_id) REFERENCES public.admission_exams(release_id, id) ON DELETE CASCADE;


--
-- Name: funding_type_evidence fk_funding_type_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_type_evidence
    ADD CONSTRAINT fk_funding_type_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: funding_type_evidence fk_funding_type_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_type_evidence
    ADD CONSTRAINT fk_funding_type_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: funding_type_evidence fk_funding_type_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_type_evidence
    ADD CONSTRAINT fk_funding_type_evidence_target_release FOREIGN KEY (release_id, funding_type_id) REFERENCES public.funding_types(release_id, id) ON DELETE CASCADE;


--
-- Name: funding_types fk_funding_types_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.funding_types
    ADD CONSTRAINT fk_funding_types_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: historical_admission_statistics fk_historical_admission_statistics_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_admission_statistics
    ADD CONSTRAINT fk_historical_admission_statistics_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: historical_statistic_evidence fk_historical_statistic_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_statistic_evidence
    ADD CONSTRAINT fk_historical_statistic_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: historical_statistic_evidence fk_historical_statistic_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_statistic_evidence
    ADD CONSTRAINT fk_historical_statistic_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: historical_statistic_evidence fk_historical_statistic_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_statistic_evidence
    ADD CONSTRAINT fk_historical_statistic_evidence_target_release FOREIGN KEY (release_id, statistic_id) REFERENCES public.historical_admission_statistics(release_id, id) ON DELETE CASCADE;


--
-- Name: historical_admission_statistics fk_historical_statistics_department_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_admission_statistics
    ADD CONSTRAINT fk_historical_statistics_department_release FOREIGN KEY (release_id, department_id) REFERENCES public.departments(release_id, id) ON DELETE RESTRICT;


--
-- Name: historical_admission_statistics fk_historical_statistics_direction_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_admission_statistics
    ADD CONSTRAINT fk_historical_statistics_direction_release FOREIGN KEY (release_id, direction_id) REFERENCES public.directions(release_id, id) ON DELETE RESTRICT;


--
-- Name: historical_admission_statistics fk_historical_statistics_funding_type_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.historical_admission_statistics
    ADD CONSTRAINT fk_historical_statistics_funding_type_release FOREIGN KEY (release_id, funding_type_id) REFERENCES public.funding_types(release_id, id) ON DELETE RESTRICT;


--
-- Name: individual_achievement_policies fk_individual_achievement_policies_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.individual_achievement_policies
    ADD CONSTRAINT fk_individual_achievement_policies_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: manual_review_evidence fk_manual_review_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_evidence
    ADD CONSTRAINT fk_manual_review_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: manual_review_evidence fk_manual_review_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_evidence
    ADD CONSTRAINT fk_manual_review_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: manual_review_evidence fk_manual_review_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_evidence
    ADD CONSTRAINT fk_manual_review_evidence_target_release FOREIGN KEY (release_id, manual_review_id) REFERENCES public.manual_review_items(release_id, id) ON DELETE CASCADE;


--
-- Name: manual_review_items fk_manual_review_items_artifact_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_items
    ADD CONSTRAINT fk_manual_review_items_artifact_release FOREIGN KEY (release_id, source_artifact_id) REFERENCES public.source_artifacts(release_id, id);


--
-- Name: manual_review_items fk_manual_review_items_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.manual_review_items
    ADD CONSTRAINT fk_manual_review_items_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: offering_evidence fk_offering_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_evidence
    ADD CONSTRAINT fk_offering_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: offering_evidence fk_offering_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_evidence
    ADD CONSTRAINT fk_offering_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: offering_evidence fk_offering_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_evidence
    ADD CONSTRAINT fk_offering_evidence_target_release FOREIGN KEY (release_id, offering_id) REFERENCES public.program_offerings(release_id, id) ON DELETE CASCADE;


--
-- Name: offering_requirement_evidence fk_offering_requirement_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_evidence
    ADD CONSTRAINT fk_offering_requirement_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: offering_requirement_evidence fk_offering_requirement_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_evidence
    ADD CONSTRAINT fk_offering_requirement_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: offering_requirement_evidence fk_offering_requirement_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_evidence
    ADD CONSTRAINT fk_offering_requirement_evidence_target_release FOREIGN KEY (release_id, link_id) REFERENCES public.offering_requirement_links(release_id, id) ON DELETE CASCADE;


--
-- Name: offering_requirement_links fk_offering_requirement_links_offering_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_links
    ADD CONSTRAINT fk_offering_requirement_links_offering_release FOREIGN KEY (release_id, offering_id) REFERENCES public.program_offerings(release_id, id) ON DELETE CASCADE;


--
-- Name: offering_requirement_links fk_offering_requirement_links_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_links
    ADD CONSTRAINT fk_offering_requirement_links_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: offering_requirement_links fk_offering_requirement_links_set_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offering_requirement_links
    ADD CONSTRAINT fk_offering_requirement_links_set_release FOREIGN KEY (release_id, requirement_set_id) REFERENCES public.admission_requirement_sets(release_id, id) ON DELETE CASCADE;


--
-- Name: place_quota_assertions fk_place_quota_assertions_campaign_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_assertions
    ADD CONSTRAINT fk_place_quota_assertions_campaign_release FOREIGN KEY (release_id, campaign_id) REFERENCES public.admission_campaigns(release_id, id) ON DELETE CASCADE;


--
-- Name: place_quota_assertions fk_place_quota_assertions_funding_type_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_assertions
    ADD CONSTRAINT fk_place_quota_assertions_funding_type_release FOREIGN KEY (release_id, funding_type_id) REFERENCES public.funding_types(release_id, id) ON DELETE RESTRICT;


--
-- Name: place_quota_assertions fk_place_quota_assertions_pool_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_assertions
    ADD CONSTRAINT fk_place_quota_assertions_pool_release FOREIGN KEY (release_id, pool_id) REFERENCES public.competition_pools(release_id, id) ON DELETE CASCADE;


--
-- Name: place_quota_assertions fk_place_quota_assertions_quota_type_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_assertions
    ADD CONSTRAINT fk_place_quota_assertions_quota_type_release FOREIGN KEY (release_id, quota_type_id) REFERENCES public.quota_types(release_id, id) ON DELETE RESTRICT;


--
-- Name: place_quota_assertions fk_place_quota_assertions_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_assertions
    ADD CONSTRAINT fk_place_quota_assertions_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: place_quota_evidence fk_place_quota_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_evidence
    ADD CONSTRAINT fk_place_quota_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: place_quota_evidence fk_place_quota_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_evidence
    ADD CONSTRAINT fk_place_quota_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: place_quota_evidence fk_place_quota_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.place_quota_evidence
    ADD CONSTRAINT fk_place_quota_evidence_target_release FOREIGN KEY (release_id, assertion_id) REFERENCES public.place_quota_assertions(release_id, id) ON DELETE CASCADE;


--
-- Name: pool_offering_evidence fk_pool_offering_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pool_offering_evidence
    ADD CONSTRAINT fk_pool_offering_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: pool_offering_evidence fk_pool_offering_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pool_offering_evidence
    ADD CONSTRAINT fk_pool_offering_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: pool_offering_evidence fk_pool_offering_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pool_offering_evidence
    ADD CONSTRAINT fk_pool_offering_evidence_target_release FOREIGN KEY (release_id, pool_offering_id) REFERENCES public.competition_pool_offerings(release_id, id) ON DELETE CASCADE;


--
-- Name: competition_pool_offerings fk_pool_offerings_offering_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_offerings
    ADD CONSTRAINT fk_pool_offerings_offering_release FOREIGN KEY (release_id, offering_id) REFERENCES public.program_offerings(release_id, id) ON DELETE CASCADE;


--
-- Name: competition_pool_offerings fk_pool_offerings_pool_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.competition_pool_offerings
    ADD CONSTRAINT fk_pool_offerings_pool_release FOREIGN KEY (release_id, pool_id) REFERENCES public.competition_pools(release_id, id) ON DELETE CASCADE;


--
-- Name: program_department_evidence fk_program_department_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_department_evidence
    ADD CONSTRAINT fk_program_department_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: program_department_evidence fk_program_department_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_department_evidence
    ADD CONSTRAINT fk_program_department_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: program_department_evidence fk_program_department_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_department_evidence
    ADD CONSTRAINT fk_program_department_evidence_target_release FOREIGN KEY (release_id, program_department_id) REFERENCES public.educational_program_departments(release_id, id) ON DELETE CASCADE;


--
-- Name: educational_program_departments fk_program_departments_department_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_program_departments
    ADD CONSTRAINT fk_program_departments_department_release FOREIGN KEY (release_id, department_id) REFERENCES public.departments(release_id, id) ON DELETE RESTRICT;


--
-- Name: educational_program_departments fk_program_departments_program_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.educational_program_departments
    ADD CONSTRAINT fk_program_departments_program_release FOREIGN KEY (release_id, program_id) REFERENCES public.educational_programs(release_id, id) ON DELETE CASCADE;


--
-- Name: program_evidence fk_program_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_evidence
    ADD CONSTRAINT fk_program_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: program_evidence fk_program_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_evidence
    ADD CONSTRAINT fk_program_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: program_evidence fk_program_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_evidence
    ADD CONSTRAINT fk_program_evidence_target_release FOREIGN KEY (release_id, program_id) REFERENCES public.educational_programs(release_id, id) ON DELETE CASCADE;


--
-- Name: program_offerings fk_program_offerings_campaign_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_offerings
    ADD CONSTRAINT fk_program_offerings_campaign_release FOREIGN KEY (release_id, campaign_id) REFERENCES public.admission_campaigns(release_id, id) ON DELETE CASCADE;


--
-- Name: program_offerings fk_program_offerings_department_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_offerings
    ADD CONSTRAINT fk_program_offerings_department_release FOREIGN KEY (release_id, department_id) REFERENCES public.departments(release_id, id) ON DELETE RESTRICT;


--
-- Name: program_offerings fk_program_offerings_direction_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_offerings
    ADD CONSTRAINT fk_program_offerings_direction_release FOREIGN KEY (release_id, direction_id) REFERENCES public.directions(release_id, id) ON DELETE RESTRICT;


--
-- Name: program_offerings fk_program_offerings_program_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_offerings
    ADD CONSTRAINT fk_program_offerings_program_release FOREIGN KEY (release_id, program_id) REFERENCES public.educational_programs(release_id, id) ON DELETE RESTRICT;


--
-- Name: program_offerings fk_program_offerings_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.program_offerings
    ADD CONSTRAINT fk_program_offerings_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: quota_type_evidence fk_quota_type_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_type_evidence
    ADD CONSTRAINT fk_quota_type_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: quota_type_evidence fk_quota_type_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_type_evidence
    ADD CONSTRAINT fk_quota_type_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: quota_type_evidence fk_quota_type_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_type_evidence
    ADD CONSTRAINT fk_quota_type_evidence_target_release FOREIGN KEY (release_id, quota_type_id) REFERENCES public.quota_types(release_id, id) ON DELETE CASCADE;


--
-- Name: quota_types fk_quota_types_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.quota_types
    ADD CONSTRAINT fk_quota_types_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: requirement_node_evidence fk_requirement_node_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_node_evidence
    ADD CONSTRAINT fk_requirement_node_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: requirement_node_evidence fk_requirement_node_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_node_evidence
    ADD CONSTRAINT fk_requirement_node_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: requirement_node_evidence fk_requirement_node_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_node_evidence
    ADD CONSTRAINT fk_requirement_node_evidence_target_release FOREIGN KEY (release_id, requirement_node_id) REFERENCES public.admission_requirement_nodes(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_requirement_nodes fk_requirement_nodes_exam_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT fk_requirement_nodes_exam_release FOREIGN KEY (release_id, exam_id) REFERENCES public.admission_exams(release_id, id) ON DELETE RESTRICT;


--
-- Name: admission_requirement_nodes fk_requirement_nodes_parent_same_tree; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT fk_requirement_nodes_parent_same_tree FOREIGN KEY (release_id, requirement_set_id, parent_id) REFERENCES public.admission_requirement_nodes(release_id, requirement_set_id, id) ON DELETE CASCADE;


--
-- Name: admission_requirement_nodes fk_requirement_nodes_set_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_nodes
    ADD CONSTRAINT fk_requirement_nodes_set_release FOREIGN KEY (release_id, requirement_set_id) REFERENCES public.admission_requirement_sets(release_id, id) ON DELETE CASCADE;


--
-- Name: requirement_set_evidence fk_requirement_set_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_set_evidence
    ADD CONSTRAINT fk_requirement_set_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: requirement_set_evidence fk_requirement_set_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_set_evidence
    ADD CONSTRAINT fk_requirement_set_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: requirement_set_evidence fk_requirement_set_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requirement_set_evidence
    ADD CONSTRAINT fk_requirement_set_evidence_target_release FOREIGN KEY (release_id, requirement_set_id) REFERENCES public.admission_requirement_sets(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_requirement_sets fk_requirement_sets_campaign_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_sets
    ADD CONSTRAINT fk_requirement_sets_campaign_release FOREIGN KEY (release_id, campaign_id) REFERENCES public.admission_campaigns(release_id, id) ON DELETE CASCADE;


--
-- Name: admission_requirement_sets fk_requirement_sets_direction_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admission_requirement_sets
    ADD CONSTRAINT fk_requirement_sets_direction_release FOREIGN KEY (release_id, direction_id) REFERENCES public.directions(release_id, id) ON DELETE RESTRICT;


--
-- Name: rule_pack_versions fk_rule_versions_pack; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_pack_versions
    ADD CONSTRAINT fk_rule_versions_pack FOREIGN KEY (rule_pack_id) REFERENCES public.rule_packs(id) ON DELETE RESTRICT;


--
-- Name: rule_pack_versions fk_rule_versions_scope; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rule_pack_versions
    ADD CONSTRAINT fk_rule_versions_scope FOREIGN KEY (scope_id) REFERENCES public.rule_scopes(id) ON DELETE RESTRICT;


--
-- Name: source_artifacts fk_source_artifacts_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_artifacts
    ADD CONSTRAINT fk_source_artifacts_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: source_evidence fk_source_evidence_artifact_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_evidence
    ADD CONSTRAINT fk_source_evidence_artifact_release FOREIGN KEY (release_id, source_artifact_id) REFERENCES public.source_artifacts(release_id, id);


--
-- Name: source_evidence fk_source_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_evidence
    ADD CONSTRAINT fk_source_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: source_observations fk_source_observations_artifact_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_observations
    ADD CONSTRAINT fk_source_observations_artifact_release FOREIGN KEY (release_id, source_artifact_id) REFERENCES public.source_artifacts(release_id, id);


--
-- Name: source_observations fk_source_observations_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_observations
    ADD CONSTRAINT fk_source_observations_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: source_relationship_evidence fk_source_relationship_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationship_evidence
    ADD CONSTRAINT fk_source_relationship_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: source_relationship_evidence fk_source_relationship_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationship_evidence
    ADD CONSTRAINT fk_source_relationship_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: source_relationship_evidence fk_source_relationship_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationship_evidence
    ADD CONSTRAINT fk_source_relationship_evidence_target_release FOREIGN KEY (release_id, relationship_id) REFERENCES public.source_relationships(release_id, id) ON DELETE CASCADE;


--
-- Name: source_relationships fk_source_relationships_artifact_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationships
    ADD CONSTRAINT fk_source_relationships_artifact_release FOREIGN KEY (release_id, source_artifact_id) REFERENCES public.source_artifacts(release_id, id);


--
-- Name: source_relationships fk_source_relationships_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.source_relationships
    ADD CONSTRAINT fk_source_relationships_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: study_plan_evidence fk_study_plan_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plan_evidence
    ADD CONSTRAINT fk_study_plan_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: study_plan_evidence fk_study_plan_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plan_evidence
    ADD CONSTRAINT fk_study_plan_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: study_plan_evidence fk_study_plan_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plan_evidence
    ADD CONSTRAINT fk_study_plan_evidence_target_release FOREIGN KEY (release_id, study_plan_id) REFERENCES public.study_plans(release_id, id) ON DELETE CASCADE;


--
-- Name: study_plans fk_study_plans_program_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plans
    ADD CONSTRAINT fk_study_plans_program_release FOREIGN KEY (release_id, program_id) REFERENCES public.educational_programs(release_id, id) ON DELETE RESTRICT;


--
-- Name: study_plans fk_study_plans_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_plans
    ADD CONSTRAINT fk_study_plans_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: subject_classification_runs fk_subject_classification_run_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classification_runs
    ADD CONSTRAINT fk_subject_classification_run_release FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE RESTRICT;


--
-- Name: subject_classification_runs fk_subject_classification_run_taxonomy; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classification_runs
    ADD CONSTRAINT fk_subject_classification_run_taxonomy FOREIGN KEY (taxonomy_key, taxonomy_version) REFERENCES public.subject_taxonomies(taxonomy_key, taxonomy_version);


--
-- Name: subject_classifications fk_subject_classifications_catalog_course; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classifications
    ADD CONSTRAINT fk_subject_classifications_catalog_course FOREIGN KEY (release_id, catalog_course_id) REFERENCES public.catalog_courses(release_id, id) ON DELETE RESTRICT;


--
-- Name: subject_classifications fk_subject_classifications_category; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classifications
    ADD CONSTRAINT fk_subject_classifications_category FOREIGN KEY (taxonomy_key, taxonomy_version, category_code) REFERENCES public.subject_taxonomy_categories(taxonomy_key, taxonomy_version, category_code) ON DELETE RESTRICT;


--
-- Name: subject_classifications fk_subject_classifications_curriculum_item; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classifications
    ADD CONSTRAINT fk_subject_classifications_curriculum_item FOREIGN KEY (release_id, curriculum_item_id) REFERENCES public.curriculum_items(release_id, id) ON DELETE RESTRICT;


--
-- Name: subject_classifications fk_subject_classifications_run_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_classifications
    ADD CONSTRAINT fk_subject_classifications_run_release FOREIGN KEY (release_id, run_id) REFERENCES public.subject_classification_runs(release_id, id) ON DELETE RESTRICT;


--
-- Name: subject_taxonomy_categories fk_subject_taxonomy_categories_taxonomy; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subject_taxonomy_categories
    ADD CONSTRAINT fk_subject_taxonomy_categories_taxonomy FOREIGN KEY (taxonomy_key, taxonomy_version) REFERENCES public.subject_taxonomies(taxonomy_key, taxonomy_version) ON DELETE RESTRICT;


--
-- Name: tuition_assertions fk_tuition_assertions_direction_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_assertions
    ADD CONSTRAINT fk_tuition_assertions_direction_release FOREIGN KEY (release_id, direction_id) REFERENCES public.directions(release_id, id) ON DELETE RESTRICT;


--
-- Name: tuition_assertions fk_tuition_assertions_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_assertions
    ADD CONSTRAINT fk_tuition_assertions_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: tuition_evidence fk_tuition_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_evidence
    ADD CONSTRAINT fk_tuition_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: tuition_evidence fk_tuition_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_evidence
    ADD CONSTRAINT fk_tuition_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: tuition_evidence fk_tuition_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tuition_evidence
    ADD CONSTRAINT fk_tuition_evidence_target_release FOREIGN KEY (release_id, tuition_assertion_id) REFERENCES public.tuition_assertions(release_id, id) ON DELETE CASCADE;


--
-- Name: universities fk_universities_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.universities
    ADD CONSTRAINT fk_universities_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: university_evidence fk_university_evidence_evidence_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.university_evidence
    ADD CONSTRAINT fk_university_evidence_evidence_release FOREIGN KEY (release_id, evidence_id) REFERENCES public.source_evidence(release_id, id) ON DELETE CASCADE;


--
-- Name: university_evidence fk_university_evidence_release_id_data_releases; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.university_evidence
    ADD CONSTRAINT fk_university_evidence_release_id_data_releases FOREIGN KEY (release_id) REFERENCES public.data_releases(id) ON DELETE CASCADE;


--
-- Name: university_evidence fk_university_evidence_target_release; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.university_evidence
    ADD CONSTRAINT fk_university_evidence_target_release FOREIGN KEY (release_id, university_id) REFERENCES public.universities(release_id, id) ON DELETE CASCADE;


--
-- PostgreSQL database dump complete
--

