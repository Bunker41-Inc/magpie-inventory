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
-- Name: pg_trgm; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA public;


--
-- Name: EXTENSION pg_trgm; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pg_trgm IS 'text similarity measurement and index searching based on trigrams';


--
-- Name: magpie_reject_ledger_mutation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.magpie_reject_ledger_mutation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  IF TG_OP = 'DELETE' AND current_setting('magpie.purging', true) = 'on' THEN
    RETURN OLD;
  END IF;
  RAISE EXCEPTION '% on % is not permitted: ledger rows are append-only', TG_OP, TG_TABLE_NAME
    USING ERRCODE = 'integrity_constraint_violation';
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: active_storage_attachments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_attachments (
    id bigint NOT NULL,
    name character varying NOT NULL,
    record_type character varying NOT NULL,
    record_id bigint NOT NULL,
    blob_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: active_storage_attachments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_attachments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_attachments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_attachments_id_seq OWNED BY public.active_storage_attachments.id;


--
-- Name: active_storage_blobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_blobs (
    id bigint NOT NULL,
    key character varying NOT NULL,
    filename character varying NOT NULL,
    content_type character varying,
    metadata text,
    service_name character varying NOT NULL,
    byte_size bigint NOT NULL,
    checksum character varying,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: active_storage_blobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_blobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_blobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_blobs_id_seq OWNED BY public.active_storage_blobs.id;


--
-- Name: active_storage_variant_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_variant_records (
    id bigint NOT NULL,
    blob_id bigint NOT NULL,
    variation_digest character varying NOT NULL
);


--
-- Name: active_storage_variant_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_variant_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_variant_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_variant_records_id_seq OWNED BY public.active_storage_variant_records.id;


--
-- Name: adjustment_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.adjustment_requests (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    number integer NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    item_id bigint NOT NULL,
    location_id bigint NOT NULL,
    lot_id bigint,
    job_id bigint,
    change character varying NOT NULL,
    quantity numeric(18,4) NOT NULL,
    quantity_before numeric(18,4) NOT NULL,
    quantity_change numeric(18,4) NOT NULL,
    reason character varying NOT NULL,
    note text,
    lot_number character varying,
    lot_expires_on date,
    serial_numbers character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    item_unit_ids bigint[] DEFAULT '{}'::bigint[] NOT NULL,
    source character varying DEFAULT 'web'::character varying NOT NULL,
    idempotency_key character varying NOT NULL,
    requested_by_id bigint NOT NULL,
    decided_by_id bigint,
    decided_at timestamp(6) without time zone,
    decision_note text,
    stock_transaction_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT adjustment_requests_approved_check CHECK ((((status)::text <> 'approved'::text) OR (stock_transaction_id IS NOT NULL))),
    CONSTRAINT adjustment_requests_change_check CHECK (((change)::text = ANY ((ARRAY['add'::character varying, 'remove'::character varying, 'set'::character varying])::text[]))),
    CONSTRAINT adjustment_requests_decided_check CHECK ((((status)::text = 'pending'::text) OR (decided_at IS NOT NULL))),
    CONSTRAINT adjustment_requests_nonzero_check CHECK ((quantity_change <> (0)::numeric)),
    CONSTRAINT adjustment_requests_source_check CHECK (((source)::text = ANY ((ARRAY['web'::character varying, 'api'::character varying, 'offline'::character varying, 'item_create'::character varying])::text[]))),
    CONSTRAINT adjustment_requests_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'approved'::character varying, 'rejected'::character varying, 'cancelled'::character varying])::text[])))
);


--
-- Name: adjustment_requests_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.adjustment_requests_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: adjustment_requests_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.adjustment_requests_id_seq OWNED BY public.adjustment_requests.id;


--
-- Name: alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.alerts (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    kind character varying NOT NULL,
    dedupe_key character varying NOT NULL,
    subject_type character varying,
    subject_id bigint,
    status character varying DEFAULT 'open'::character varying NOT NULL,
    severity character varying DEFAULT 'warning'::character varying NOT NULL,
    title character varying NOT NULL,
    body character varying,
    url_path character varying,
    data jsonb DEFAULT '{}'::jsonb NOT NULL,
    triggered_at timestamp(6) without time zone NOT NULL,
    resolved_at timestamp(6) without time zone,
    dismissed_by_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT alerts_severity_check CHECK (((severity)::text = ANY ((ARRAY['info'::character varying, 'warning'::character varying, 'critical'::character varying])::text[]))),
    CONSTRAINT alerts_status_check CHECK (((status)::text = ANY ((ARRAY['open'::character varying, 'resolved'::character varying, 'dismissed'::character varying])::text[])))
);


--
-- Name: alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.alerts_id_seq OWNED BY public.alerts.id;


--
-- Name: api_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.api_tokens (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint NOT NULL,
    name character varying NOT NULL,
    token_digest character varying NOT NULL,
    token_prefix character varying NOT NULL,
    scopes character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    kind character varying DEFAULT 'personal'::character varying NOT NULL,
    last_used_at timestamp(6) without time zone,
    expires_at timestamp(6) without time zone,
    revoked_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    device_name character varying,
    platform character varying,
    app_version character varying,
    device_id character varying,
    CONSTRAINT api_tokens_kind_check CHECK (((kind)::text = ANY ((ARRAY['personal'::character varying, 'device'::character varying, 'integration'::character varying])::text[])))
);


--
-- Name: api_tokens_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.api_tokens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: api_tokens_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.api_tokens_id_seq OWNED BY public.api_tokens.id;


--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: audit_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.audit_events (
    id bigint NOT NULL,
    organization_id bigint,
    user_id bigint,
    action character varying NOT NULL,
    auditable_type character varying,
    auditable_id bigint,
    data jsonb DEFAULT '{}'::jsonb NOT NULL,
    ip_address character varying,
    user_agent character varying,
    request_id character varying,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: audit_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.audit_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: audit_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.audit_events_id_seq OWNED BY public.audit_events.id;


--
-- Name: categories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.categories (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    name character varying NOT NULL,
    color character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: categories_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.categories_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: categories_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.categories_id_seq OWNED BY public.categories.id;


--
-- Name: checkout_returns; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.checkout_returns (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    checkout_id bigint NOT NULL,
    location_id bigint NOT NULL,
    quantity numeric(18,4) NOT NULL,
    outcome character varying DEFAULT 'returned'::character varying NOT NULL,
    condition character varying,
    notes text,
    returned_by_id bigint,
    stock_transaction_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT checkout_returns_outcome_check CHECK (((outcome)::text = ANY ((ARRAY['returned'::character varying, 'lost'::character varying])::text[]))),
    CONSTRAINT checkout_returns_quantity_check CHECK ((quantity > (0)::numeric))
);


--
-- Name: checkout_returns_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.checkout_returns_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: checkout_returns_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.checkout_returns_id_seq OWNED BY public.checkout_returns.id;


--
-- Name: checkouts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.checkouts (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    item_id bigint NOT NULL,
    item_unit_id bigint,
    location_id bigint NOT NULL,
    person_id bigint,
    job_id bigint,
    quantity numeric(18,4) NOT NULL,
    returned_quantity numeric(18,4) DEFAULT 0.0 NOT NULL,
    lost_quantity numeric(18,4) DEFAULT 0.0 NOT NULL,
    status character varying DEFAULT 'out'::character varying NOT NULL,
    checked_out_at timestamp(6) without time zone NOT NULL,
    due_at timestamp(6) without time zone,
    returned_at timestamp(6) without time zone,
    condition_out character varying,
    notes text,
    checked_out_by_id bigint,
    checkout_transaction_id bigint,
    overdue_notified_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    lot_id bigint,
    CONSTRAINT checkouts_assignee_check CHECK (((person_id IS NOT NULL) OR (job_id IS NOT NULL))),
    CONSTRAINT checkouts_quantity_check CHECK ((quantity > (0)::numeric)),
    CONSTRAINT checkouts_returned_check CHECK (((returned_quantity + lost_quantity) <= quantity)),
    CONSTRAINT checkouts_status_check CHECK (((status)::text = ANY ((ARRAY['out'::character varying, 'partially_returned'::character varying, 'returned'::character varying, 'lost'::character varying])::text[])))
);


--
-- Name: checkouts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.checkouts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: checkouts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.checkouts_id_seq OWNED BY public.checkouts.id;


--
-- Name: comments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.comments (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    commentable_type character varying NOT NULL,
    commentable_id bigint NOT NULL,
    user_id bigint NOT NULL,
    body text NOT NULL,
    mentioned_user_ids bigint[] DEFAULT '{}'::bigint[] NOT NULL,
    deleted_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: comments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.comments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: comments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.comments_id_seq OWNED BY public.comments.id;


--
-- Name: count_templates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.count_templates (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    name character varying NOT NULL,
    count_type character varying DEFAULT 'partial'::character varying NOT NULL,
    scope jsonb DEFAULT '{}'::jsonb NOT NULL,
    blind boolean DEFAULT false NOT NULL,
    frequency character varying DEFAULT 'monthly'::character varying NOT NULL,
    "interval" integer DEFAULT 1 NOT NULL,
    cycle_size integer,
    next_run_on date NOT NULL,
    assignee_user_ids bigint[] DEFAULT '{}'::bigint[] NOT NULL,
    active boolean DEFAULT true NOT NULL,
    last_run_at timestamp(6) without time zone,
    created_by_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT count_templates_frequency_check CHECK (((frequency)::text = ANY ((ARRAY['daily'::character varying, 'weekly'::character varying, 'monthly'::character varying])::text[]))),
    CONSTRAINT count_templates_interval_check CHECK ((("interval" >= 1) AND ("interval" <= 52)))
);


--
-- Name: count_templates_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.count_templates_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: count_templates_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.count_templates_id_seq OWNED BY public.count_templates.id;


--
-- Name: custom_field_definitions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.custom_field_definitions (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    name character varying NOT NULL,
    field_type character varying DEFAULT 'text'::character varying NOT NULL,
    options character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    required boolean DEFAULT false NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT custom_field_definitions_type_check CHECK (((field_type)::text = ANY ((ARRAY['text'::character varying, 'long_text'::character varying, 'number'::character varying, 'date'::character varying, 'checkbox'::character varying, 'dropdown'::character varying, 'url'::character varying, 'phone'::character varying, 'email'::character varying])::text[])))
);


--
-- Name: custom_field_definitions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.custom_field_definitions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: custom_field_definitions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.custom_field_definitions_id_seq OWNED BY public.custom_field_definitions.id;


--
-- Name: exports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.exports (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint NOT NULL,
    kind character varying NOT NULL,
    format character varying NOT NULL,
    filters jsonb DEFAULT '{}'::jsonb NOT NULL,
    status character varying DEFAULT 'queued'::character varying NOT NULL,
    row_count integer,
    error text,
    completed_at timestamp(6) without time zone,
    expires_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT exports_format_check CHECK (((format)::text = ANY ((ARRAY['csv'::character varying, 'xlsx'::character varying, 'pdf'::character varying, 'zip'::character varying])::text[]))),
    CONSTRAINT exports_status_check CHECK (((status)::text = ANY ((ARRAY['queued'::character varying, 'processing'::character varying, 'completed'::character varying, 'failed'::character varying])::text[])))
);


--
-- Name: exports_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.exports_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: exports_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.exports_id_seq OWNED BY public.exports.id;


--
-- Name: favorites; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.favorites (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint NOT NULL,
    item_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: favorites_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.favorites_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: favorites_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.favorites_id_seq OWNED BY public.favorites.id;


--
-- Name: folders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.folders (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    parent_id bigint,
    ancestor_ids bigint[] DEFAULT '{}'::bigint[] NOT NULL,
    name character varying NOT NULL,
    color character varying,
    "position" integer DEFAULT 0 NOT NULL,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: folders_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.folders_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: folders_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.folders_id_seq OWNED BY public.folders.id;


--
-- Name: import_rows; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.import_rows (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    import_id bigint NOT NULL,
    row_number integer NOT NULL,
    data jsonb DEFAULT '[]'::jsonb NOT NULL,
    parsed jsonb DEFAULT '{}'::jsonb NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    action character varying,
    row_errors jsonb DEFAULT '[]'::jsonb NOT NULL,
    item_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT import_rows_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'valid'::character varying, 'invalid'::character varying, 'imported'::character varying, 'skipped'::character varying, 'failed'::character varying])::text[])))
);


--
-- Name: import_rows_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.import_rows_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: import_rows_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.import_rows_id_seq OWNED BY public.import_rows.id;


--
-- Name: imports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.imports (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint NOT NULL,
    status character varying DEFAULT 'uploaded'::character varying NOT NULL,
    source character varying DEFAULT 'generic'::character varying NOT NULL,
    filename character varying,
    headers jsonb DEFAULT '[]'::jsonb NOT NULL,
    mapping jsonb DEFAULT '{}'::jsonb NOT NULL,
    options jsonb DEFAULT '{}'::jsonb NOT NULL,
    totals jsonb DEFAULT '{}'::jsonb NOT NULL,
    row_count integer DEFAULT 0 NOT NULL,
    valid_count integer DEFAULT 0 NOT NULL,
    error_count integer DEFAULT 0 NOT NULL,
    created_count integer DEFAULT 0 NOT NULL,
    updated_count integer DEFAULT 0 NOT NULL,
    processed_count integer DEFAULT 0 NOT NULL,
    failure text,
    started_at timestamp(6) without time zone,
    completed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT imports_status_check CHECK (((status)::text = ANY ((ARRAY['uploaded'::character varying, 'validated'::character varying, 'importing'::character varying, 'completed'::character varying, 'failed'::character varying])::text[])))
);


--
-- Name: imports_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.imports_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: imports_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.imports_id_seq OWNED BY public.imports.id;


--
-- Name: invitations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.invitations (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    email character varying NOT NULL,
    role_id bigint NOT NULL,
    invited_by_id bigint NOT NULL,
    token_digest character varying NOT NULL,
    location_ids bigint[] DEFAULT '{}'::bigint[] NOT NULL,
    message text,
    expires_at timestamp(6) without time zone NOT NULL,
    accepted_at timestamp(6) without time zone,
    accepted_by_id bigint,
    revoked_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: invitations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.invitations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: invitations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.invitations_id_seq OWNED BY public.invitations.id;


--
-- Name: item_barcodes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.item_barcodes (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    item_id bigint NOT NULL,
    value character varying NOT NULL,
    lookup_value character varying NOT NULL,
    symbology character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    item_pack_id bigint
);


--
-- Name: item_barcodes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.item_barcodes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: item_barcodes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.item_barcodes_id_seq OWNED BY public.item_barcodes.id;


--
-- Name: item_groups; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.item_groups (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    name character varying NOT NULL,
    option_names character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: item_groups_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.item_groups_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: item_groups_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.item_groups_id_seq OWNED BY public.item_groups.id;


--
-- Name: item_packs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.item_packs (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    item_id bigint NOT NULL,
    name character varying NOT NULL,
    quantity numeric(18,4) NOT NULL,
    for_ordering boolean DEFAULT false NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT item_packs_quantity_check CHECK (((quantity > (0)::numeric) AND (quantity <> (1)::numeric)))
);


--
-- Name: item_packs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.item_packs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: item_packs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.item_packs_id_seq OWNED BY public.item_packs.id;


--
-- Name: item_tags; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.item_tags (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    item_id bigint NOT NULL,
    tag_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: item_tags_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.item_tags_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: item_tags_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.item_tags_id_seq OWNED BY public.item_tags.id;


--
-- Name: item_units; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.item_units (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    item_id bigint NOT NULL,
    location_id bigint,
    serial_number character varying NOT NULL,
    status character varying DEFAULT 'in_stock'::character varying NOT NULL,
    condition character varying,
    acquired_on date,
    warranty_expires_on date,
    maintenance_due_on date,
    maintenance_interval_days integer,
    notes text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT item_units_location_check CHECK ((((status)::text = 'in_stock'::text) = (location_id IS NOT NULL))),
    CONSTRAINT item_units_status_check CHECK (((status)::text = ANY ((ARRAY['in_stock'::character varying, 'checked_out'::character varying, 'retired'::character varying, 'lost'::character varying])::text[])))
);


--
-- Name: item_units_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.item_units_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: item_units_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.item_units_id_seq OWNED BY public.item_units.id;


--
-- Name: items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.items (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    folder_id bigint,
    category_id bigint,
    unit_id bigint,
    vendor_id bigint,
    number integer NOT NULL,
    code character varying NOT NULL,
    name character varying NOT NULL,
    description text,
    sku character varying,
    vendor_sku character varying,
    item_type character varying DEFAULT 'consumable'::character varying NOT NULL,
    serialized boolean DEFAULT false NOT NULL,
    track_lots boolean DEFAULT false NOT NULL,
    track_expiry boolean DEFAULT false NOT NULL,
    cost numeric(15,4),
    price numeric(15,4),
    min_quantity numeric(18,4),
    reorder_quantity numeric(18,4),
    quantity_on_hand numeric(18,4) DEFAULT 0.0 NOT NULL,
    custom_fields jsonb DEFAULT '{}'::jsonb NOT NULL,
    notes text,
    archived_at timestamp(6) without time zone,
    created_by_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    search_vector tsvector GENERATED ALWAYS AS ((((setweight(to_tsvector('simple'::regconfig, (COALESCE(name, ''::character varying))::text), 'A'::"char") || setweight(to_tsvector('simple'::regconfig, (COALESCE(sku, ''::character varying))::text), 'A'::"char")) || setweight(to_tsvector('simple'::regconfig, COALESCE(description, ''::text)), 'C'::"char")) || setweight(to_tsvector('simple'::regconfig, COALESCE(notes, ''::text)), 'D'::"char"))) STORED,
    item_group_id bigint,
    variant_options jsonb DEFAULT '{}'::jsonb NOT NULL,
    part_numbers character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    CONSTRAINT items_cost_check CHECK (((cost IS NULL) OR (cost >= (0)::numeric))),
    CONSTRAINT items_item_type_check CHECK (((item_type)::text = ANY ((ARRAY['consumable'::character varying, 'equipment'::character varying])::text[]))),
    CONSTRAINT items_min_quantity_check CHECK (((min_quantity IS NULL) OR (min_quantity >= (0)::numeric))),
    CONSTRAINT items_price_check CHECK (((price IS NULL) OR (price >= (0)::numeric))),
    CONSTRAINT items_reorder_quantity_check CHECK (((reorder_quantity IS NULL) OR (reorder_quantity > (0)::numeric))),
    CONSTRAINT items_serialized_or_lots_check CHECK ((NOT (serialized AND track_lots)))
);


--
-- Name: items_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.items_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: items_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.items_id_seq OWNED BY public.items.id;


--
-- Name: jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.jobs (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    number integer NOT NULL,
    name character varying NOT NULL,
    client_name character varying,
    location_id bigint,
    status character varying DEFAULT 'planned'::character varying NOT NULL,
    starts_on date,
    ends_on date,
    notes text,
    created_by_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    vehicle character varying,
    vin character varying,
    CONSTRAINT jobs_status_check CHECK (((status)::text = ANY ((ARRAY['planned'::character varying, 'active'::character varying, 'completed'::character varying, 'cancelled'::character varying])::text[])))
);


--
-- Name: jobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.jobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: jobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.jobs_id_seq OWNED BY public.jobs.id;


--
-- Name: kit_lines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.kit_lines (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    kit_id bigint NOT NULL,
    item_id bigint NOT NULL,
    quantity numeric(18,4) NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT kit_lines_quantity_positive CHECK ((quantity > (0)::numeric))
);


--
-- Name: kit_lines_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.kit_lines_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: kit_lines_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.kit_lines_id_seq OWNED BY public.kit_lines.id;


--
-- Name: kits; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.kits (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    name character varying NOT NULL,
    notes text,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: kits_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.kits_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: kits_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.kits_id_seq OWNED BY public.kits.id;


--
-- Name: locations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.locations (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    parent_id bigint,
    ancestor_ids bigint[] DEFAULT '{}'::bigint[] NOT NULL,
    name character varying NOT NULL,
    kind character varying DEFAULT 'area'::character varying NOT NULL,
    code character varying NOT NULL,
    description text,
    address text,
    "position" integer DEFAULT 0 NOT NULL,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT locations_kind_check CHECK (((kind)::text = ANY ((ARRAY['warehouse'::character varying, 'store'::character varying, 'building'::character varying, 'room'::character varying, 'area'::character varying, 'aisle'::character varying, 'shelf'::character varying, 'bin'::character varying, 'vehicle'::character varying, 'job_site'::character varying, 'other'::character varying])::text[])))
);


--
-- Name: locations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.locations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: locations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.locations_id_seq OWNED BY public.locations.id;


--
-- Name: lots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.lots (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    item_id bigint NOT NULL,
    number character varying NOT NULL,
    expires_on date,
    notes text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: lots_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.lots_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: lots_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.lots_id_seq OWNED BY public.lots.id;


--
-- Name: membership_locations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.membership_locations (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    membership_id bigint NOT NULL,
    location_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: membership_locations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.membership_locations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: membership_locations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.membership_locations_id_seq OWNED BY public.membership_locations.id;


--
-- Name: memberships; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.memberships (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint NOT NULL,
    role_id bigint NOT NULL,
    status character varying DEFAULT 'active'::character varying NOT NULL,
    invited_by_id bigint,
    notification_preferences jsonb DEFAULT '{}'::jsonb NOT NULL,
    last_active_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT memberships_status_check CHECK (((status)::text = ANY ((ARRAY['active'::character varying, 'suspended'::character varying])::text[])))
);


--
-- Name: memberships_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.memberships_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: memberships_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.memberships_id_seq OWNED BY public.memberships.id;


--
-- Name: notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notifications (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint NOT NULL,
    alert_id bigint,
    kind character varying NOT NULL,
    title character varying NOT NULL,
    body character varying,
    url_path character varying,
    read_at timestamp(6) without time zone,
    emailed_at timestamp(6) without time zone,
    pushed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: notifications_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.notifications_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: notifications_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.notifications_id_seq OWNED BY public.notifications.id;


--
-- Name: number_sequences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.number_sequences (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    key character varying NOT NULL,
    last_value bigint DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: number_sequences_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.number_sequences_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: number_sequences_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.number_sequences_id_seq OWNED BY public.number_sequences.id;


--
-- Name: offline_mutations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.offline_mutations (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint NOT NULL,
    api_token_id bigint,
    client_operation_id character varying NOT NULL,
    operation_type character varying NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    status character varying NOT NULL,
    result jsonb DEFAULT '{}'::jsonb NOT NULL,
    client_recorded_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT offline_mutations_status_check CHECK (((status)::text = ANY ((ARRAY['applied'::character varying, 'conflict'::character varying, 'rejected'::character varying])::text[])))
);


--
-- Name: offline_mutations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.offline_mutations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: offline_mutations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.offline_mutations_id_seq OWNED BY public.offline_mutations.id;


--
-- Name: organizations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.organizations (
    id bigint NOT NULL,
    name character varying NOT NULL,
    slug character varying NOT NULL,
    time_zone character varying DEFAULT 'UTC'::character varying NOT NULL,
    currency character varying(3) DEFAULT 'USD'::character varying NOT NULL,
    use_case character varying,
    demo boolean DEFAULT false NOT NULL,
    settings jsonb DEFAULT '{}'::jsonb NOT NULL,
    onboarded_at timestamp(6) without time zone,
    deletion_scheduled_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    plan_key character varying DEFAULT 'default'::character varying NOT NULL,
    subscription_status character varying DEFAULT 'none'::character varying NOT NULL,
    stripe_customer_id character varying,
    stripe_subscription_id character varying,
    trial_ends_at timestamp(6) without time zone,
    current_period_ends_at timestamp(6) without time zone,
    deletion_requested_by_id bigint,
    beta_joined_at timestamp(6) without time zone
);


--
-- Name: organizations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.organizations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: organizations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.organizations_id_seq OWNED BY public.organizations.id;


--
-- Name: people; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.people (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    name character varying NOT NULL,
    email character varying,
    phone character varying,
    user_id bigint,
    notes text,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: people_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.people_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: people_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.people_id_seq OWNED BY public.people.id;


--
-- Name: pick_list_line_units; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pick_list_line_units (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    pick_list_line_id bigint NOT NULL,
    item_unit_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: pick_list_line_units_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.pick_list_line_units_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: pick_list_line_units_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.pick_list_line_units_id_seq OWNED BY public.pick_list_line_units.id;


--
-- Name: pick_list_lines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pick_list_lines (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    pick_list_id bigint NOT NULL,
    item_id bigint NOT NULL,
    location_id bigint NOT NULL,
    quantity_requested numeric(18,4) NOT NULL,
    quantity_picked numeric(18,4) DEFAULT 0.0 NOT NULL,
    shortage_reason character varying,
    "position" integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    lot_id bigint,
    CONSTRAINT pick_lines_picked_check CHECK ((quantity_picked >= (0)::numeric)),
    CONSTRAINT pick_lines_requested_check CHECK ((quantity_requested > (0)::numeric))
);


--
-- Name: pick_list_lines_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.pick_list_lines_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: pick_list_lines_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.pick_list_lines_id_seq OWNED BY public.pick_list_lines.id;


--
-- Name: pick_lists; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pick_lists (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    number integer NOT NULL,
    name character varying NOT NULL,
    status character varying DEFAULT 'draft'::character varying NOT NULL,
    outcome character varying DEFAULT 'deduct'::character varying NOT NULL,
    destination_location_id bigint,
    job_id bigint,
    destination character varying,
    assigned_to_id bigint,
    due_on date,
    notes text,
    created_by_id bigint,
    completion_transaction_id bigint,
    readied_at timestamp(6) without time zone,
    started_at timestamp(6) without time zone,
    completed_at timestamp(6) without time zone,
    cancelled_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT pick_lists_destination_check CHECK ((((outcome)::text = 'deduct'::text) OR (destination_location_id IS NOT NULL))),
    CONSTRAINT pick_lists_outcome_check CHECK (((outcome)::text = ANY ((ARRAY['deduct'::character varying, 'move'::character varying])::text[]))),
    CONSTRAINT pick_lists_status_check CHECK (((status)::text = ANY ((ARRAY['draft'::character varying, 'ready'::character varying, 'picking'::character varying, 'completed'::character varying, 'cancelled'::character varying])::text[])))
);


--
-- Name: pick_lists_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.pick_lists_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: pick_lists_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.pick_lists_id_seq OWNED BY public.pick_lists.id;


--
-- Name: processed_webhook_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.processed_webhook_events (
    id bigint NOT NULL,
    provider character varying NOT NULL,
    event_id character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: processed_webhook_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.processed_webhook_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: processed_webhook_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.processed_webhook_events_id_seq OWNED BY public.processed_webhook_events.id;


--
-- Name: purchase_order_lines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.purchase_order_lines (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    purchase_order_id bigint NOT NULL,
    item_id bigint NOT NULL,
    quantity_ordered numeric(18,4) NOT NULL,
    quantity_received numeric(18,4) DEFAULT 0.0 NOT NULL,
    unit_cost numeric(15,4) DEFAULT 0.0 NOT NULL,
    units_per_package numeric(18,4) DEFAULT 1.0 NOT NULL,
    vendor_sku character varying,
    notes text,
    "position" integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    quantity_short numeric(18,4) DEFAULT 0.0 NOT NULL,
    CONSTRAINT po_lines_ordered_check CHECK ((quantity_ordered > (0)::numeric)),
    CONSTRAINT po_lines_package_check CHECK ((units_per_package > (0)::numeric)),
    CONSTRAINT po_lines_received_check CHECK ((quantity_received >= (0)::numeric)),
    CONSTRAINT po_lines_short_check CHECK ((quantity_short >= (0)::numeric))
);


--
-- Name: purchase_order_lines_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.purchase_order_lines_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: purchase_order_lines_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.purchase_order_lines_id_seq OWNED BY public.purchase_order_lines.id;


--
-- Name: purchase_orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.purchase_orders (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    number integer NOT NULL,
    vendor_id bigint NOT NULL,
    ship_to_location_id bigint,
    status character varying DEFAULT 'draft'::character varying NOT NULL,
    currency character varying(3) NOT NULL,
    tax numeric(15,4) DEFAULT 0.0 NOT NULL,
    shipping numeric(15,4) DEFAULT 0.0 NOT NULL,
    discount numeric(15,4) DEFAULT 0.0 NOT NULL,
    expected_on date,
    notes text,
    vendor_notes text,
    created_by_id bigint,
    submitted_by_id bigint,
    approved_by_id bigint,
    submitted_at timestamp(6) without time zone,
    approved_at timestamp(6) without time zone,
    ordered_at timestamp(6) without time zone,
    received_at timestamp(6) without time zone,
    closed_at timestamp(6) without time zone,
    cancelled_at timestamp(6) without time zone,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    stock_count_id bigint,
    CONSTRAINT purchase_orders_status_check CHECK (((status)::text = ANY ((ARRAY['draft'::character varying, 'pending_approval'::character varying, 'approved'::character varying, 'ordered'::character varying, 'partially_received'::character varying, 'received'::character varying, 'closed'::character varying, 'cancelled'::character varying])::text[])))
);


--
-- Name: purchase_orders_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.purchase_orders_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: purchase_orders_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.purchase_orders_id_seq OWNED BY public.purchase_orders.id;


--
-- Name: push_devices; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.push_devices (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    organization_id bigint NOT NULL,
    platform character varying NOT NULL,
    token character varying NOT NULL,
    last_seen_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: push_devices_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.push_devices_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: push_devices_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.push_devices_id_seq OWNED BY public.push_devices.id;


--
-- Name: receipt_lines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.receipt_lines (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    receipt_id bigint NOT NULL,
    purchase_order_line_id bigint NOT NULL,
    quantity numeric(18,4) NOT NULL,
    lot_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    item_unit_ids bigint[] DEFAULT '{}'::bigint[] NOT NULL,
    CONSTRAINT receipt_lines_quantity_check CHECK ((quantity > (0)::numeric))
);


--
-- Name: receipt_lines_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.receipt_lines_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: receipt_lines_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.receipt_lines_id_seq OWNED BY public.receipt_lines.id;


--
-- Name: receipts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.receipts (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    purchase_order_id bigint NOT NULL,
    location_id bigint NOT NULL,
    idempotency_key character varying NOT NULL,
    received_by_id bigint,
    stock_transaction_id bigint,
    notes text,
    received_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: receipts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.receipts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: receipts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.receipts_id_seq OWNED BY public.receipts.id;


--
-- Name: recent_views; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.recent_views (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint NOT NULL,
    item_id bigint NOT NULL,
    viewed_at timestamp(6) without time zone NOT NULL
);


--
-- Name: recent_views_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.recent_views_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: recent_views_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.recent_views_id_seq OWNED BY public.recent_views.id;


--
-- Name: reorder_levels; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reorder_levels (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    item_id bigint NOT NULL,
    location_id bigint NOT NULL,
    min_quantity numeric(18,4) NOT NULL,
    reorder_quantity numeric(18,4),
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT reorder_levels_min_quantity_check CHECK ((min_quantity >= (0)::numeric)),
    CONSTRAINT reorder_levels_reorder_quantity_check CHECK (((reorder_quantity IS NULL) OR (reorder_quantity > (0)::numeric)))
);


--
-- Name: reorder_levels_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.reorder_levels_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: reorder_levels_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.reorder_levels_id_seq OWNED BY public.reorder_levels.id;


--
-- Name: reservations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reservations (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    item_id bigint NOT NULL,
    location_id bigint NOT NULL,
    job_id bigint,
    pick_list_id bigint,
    quantity numeric(18,4) NOT NULL,
    status character varying DEFAULT 'active'::character varying NOT NULL,
    created_by_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT reservations_quantity_check CHECK ((quantity > (0)::numeric)),
    CONSTRAINT reservations_status_check CHECK (((status)::text = ANY ((ARRAY['active'::character varying, 'released'::character varying, 'fulfilled'::character varying])::text[])))
);


--
-- Name: reservations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.reservations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: reservations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.reservations_id_seq OWNED BY public.reservations.id;


--
-- Name: roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roles (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    key character varying NOT NULL,
    name character varying NOT NULL,
    description character varying,
    permissions character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    system boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    crew_screens boolean DEFAULT false NOT NULL,
    crew_jobs character varying[] DEFAULT '{}'::character varying[] NOT NULL
);


--
-- Name: roles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.roles_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: roles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.roles_id_seq OWNED BY public.roles.id;


--
-- Name: sales_imports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sales_imports (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint,
    location_id bigint,
    filename character varying NOT NULL,
    status character varying DEFAULT 'previewed'::character varying NOT NULL,
    lines jsonb DEFAULT '[]'::jsonb NOT NULL,
    unmatched jsonb DEFAULT '[]'::jsonb NOT NULL,
    results jsonb DEFAULT '{}'::jsonb NOT NULL,
    applied_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    checksum character varying,
    CONSTRAINT sales_imports_status_check CHECK (((status)::text = ANY ((ARRAY['previewed'::character varying, 'applied'::character varying])::text[])))
);


--
-- Name: sales_imports_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sales_imports_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sales_imports_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sales_imports_id_seq OWNED BY public.sales_imports.id;


--
-- Name: saved_reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.saved_reports (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    user_id bigint NOT NULL,
    report_key character varying NOT NULL,
    name character varying NOT NULL,
    filters jsonb DEFAULT '{}'::jsonb NOT NULL,
    shared boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: saved_reports_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.saved_reports_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: saved_reports_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.saved_reports_id_seq OWNED BY public.saved_reports.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: solid_errors; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_errors (
    id bigint NOT NULL,
    exception_class text NOT NULL,
    message text NOT NULL,
    severity text NOT NULL,
    source text,
    resolved_at timestamp(6) without time zone,
    fingerprint character varying(64) NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_errors_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_errors_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_errors_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_errors_id_seq OWNED BY public.solid_errors.id;


--
-- Name: solid_errors_occurrences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_errors_occurrences (
    id bigint NOT NULL,
    error_id bigint NOT NULL,
    backtrace text,
    context json,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_errors_occurrences_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_errors_occurrences_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_errors_occurrences_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_errors_occurrences_id_seq OWNED BY public.solid_errors_occurrences.id;


--
-- Name: stock_count_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_count_assignments (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    stock_count_id bigint NOT NULL,
    user_id bigint NOT NULL,
    location_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: stock_count_assignments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_count_assignments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_count_assignments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_count_assignments_id_seq OWNED BY public.stock_count_assignments.id;


--
-- Name: stock_count_entries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_count_entries (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    stock_count_id bigint NOT NULL,
    stock_count_line_id bigint NOT NULL,
    user_id bigint NOT NULL,
    mode character varying DEFAULT 'add'::character varying NOT NULL,
    quantity numeric(18,4) NOT NULL,
    round integer NOT NULL,
    source character varying DEFAULT 'manual'::character varying NOT NULL,
    client_uuid character varying NOT NULL,
    scanned_value character varying,
    item_unit_id bigint,
    device_id character varying,
    recorded_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    packs jsonb DEFAULT '{}'::jsonb NOT NULL,
    CONSTRAINT stock_count_entries_mode_check CHECK (((mode)::text = ANY ((ARRAY['add'::character varying, 'set'::character varying])::text[]))),
    CONSTRAINT stock_count_entries_set_check CHECK ((((mode)::text = 'add'::text) OR (quantity >= (0)::numeric))),
    CONSTRAINT stock_count_entries_source_check CHECK (((source)::text = ANY ((ARRAY['scan'::character varying, 'manual'::character varying, 'offline'::character varying, 'import'::character varying])::text[])))
);


--
-- Name: stock_count_entries_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_count_entries_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_count_entries_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_count_entries_id_seq OWNED BY public.stock_count_entries.id;


--
-- Name: stock_count_lines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_count_lines (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    stock_count_id bigint NOT NULL,
    item_id bigint NOT NULL,
    location_id bigint NOT NULL,
    lot_id bigint,
    expected_quantity numeric(18,4) DEFAULT 0.0 NOT NULL,
    counted_quantity numeric(18,4),
    round integer DEFAULT 1 NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    resolution character varying,
    resolution_note text,
    added_during_count boolean DEFAULT false NOT NULL,
    first_counted_at timestamp(6) without time zone,
    counted_at timestamp(6) without time zone,
    last_counted_by_id bigint,
    resolved_by_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    matched boolean,
    CONSTRAINT stock_count_lines_counted_check CHECK (((counted_quantity IS NULL) OR (counted_quantity >= (0)::numeric))),
    CONSTRAINT stock_count_lines_resolution_check CHECK (((resolution IS NULL) OR ((resolution)::text = ANY ((ARRAY['adjust'::character varying, 'keep'::character varying])::text[])))),
    CONSTRAINT stock_count_lines_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'counted'::character varying, 'recount'::character varying])::text[])))
);


--
-- Name: stock_count_lines_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_count_lines_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_count_lines_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_count_lines_id_seq OWNED BY public.stock_count_lines.id;


--
-- Name: stock_count_unknown_scans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_count_unknown_scans (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    stock_count_id bigint NOT NULL,
    location_id bigint,
    user_id bigint NOT NULL,
    value character varying NOT NULL,
    quantity numeric(18,4) DEFAULT 1.0 NOT NULL,
    status character varying DEFAULT 'open'::character varying NOT NULL,
    client_uuid character varying NOT NULL,
    resolved_item_id bigint,
    resolved_by_id bigint,
    resolved_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT unknown_scans_status_check CHECK (((status)::text = ANY ((ARRAY['open'::character varying, 'linked'::character varying, 'created'::character varying, 'dismissed'::character varying])::text[])))
);


--
-- Name: stock_count_unknown_scans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_count_unknown_scans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_count_unknown_scans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_count_unknown_scans_id_seq OWNED BY public.stock_count_unknown_scans.id;


--
-- Name: stock_counts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_counts (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    number integer NOT NULL,
    name character varying NOT NULL,
    status character varying DEFAULT 'draft'::character varying NOT NULL,
    count_type character varying DEFAULT 'partial'::character varying NOT NULL,
    scope jsonb DEFAULT '{}'::jsonb NOT NULL,
    blind boolean DEFAULT false NOT NULL,
    due_on date,
    notes text,
    snapshot_at timestamp(6) without time zone,
    started_at timestamp(6) without time zone,
    submitted_at timestamp(6) without time zone,
    completed_at timestamp(6) without time zone,
    voided_at timestamp(6) without time zone,
    void_reason text,
    uncounted_policy character varying,
    created_by_id bigint,
    completed_by_id bigint,
    recount_of_id bigint,
    count_template_id bigint,
    completion_transaction_id bigint,
    lines_count integer DEFAULT 0 NOT NULL,
    counted_lines_count integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    matched_lines_count integer,
    adjusted_lines_count integer,
    net_adjustment_value numeric(18,4),
    gross_adjustment_value numeric(18,4),
    CONSTRAINT stock_counts_status_check CHECK (((status)::text = ANY ((ARRAY['draft'::character varying, 'in_progress'::character varying, 'in_review'::character varying, 'completed'::character varying, 'voided'::character varying])::text[]))),
    CONSTRAINT stock_counts_type_check CHECK (((count_type)::text = ANY ((ARRAY['full'::character varying, 'partial'::character varying, 'cycle'::character varying, 'recount'::character varying])::text[]))),
    CONSTRAINT stock_counts_uncounted_check CHECK (((uncounted_policy IS NULL) OR ((uncounted_policy)::text = ANY ((ARRAY['keep'::character varying, 'zero'::character varying])::text[]))))
);


--
-- Name: stock_counts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_counts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_counts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_counts_id_seq OWNED BY public.stock_counts.id;


--
-- Name: stock_levels; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_levels (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    item_id bigint NOT NULL,
    location_id bigint NOT NULL,
    lot_id bigint,
    quantity numeric(18,4) DEFAULT 0.0 NOT NULL,
    last_movement_at timestamp(6) without time zone,
    last_counted_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: stock_levels_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_levels_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_levels_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_levels_id_seq OWNED BY public.stock_levels.id;


--
-- Name: stock_movements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_movements (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    stock_transaction_id bigint NOT NULL,
    item_id bigint NOT NULL,
    location_id bigint NOT NULL,
    lot_id bigint,
    item_unit_id bigint,
    reason character varying NOT NULL,
    quantity_delta numeric(18,4) NOT NULL,
    quantity_after numeric(18,4) NOT NULL,
    unit_cost numeric(15,4),
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT stock_movements_nonzero_check CHECK ((quantity_delta <> (0)::numeric)),
    CONSTRAINT stock_movements_reason_check CHECK (((reason)::text = ANY ((ARRAY['initial'::character varying, 'receipt'::character varying, 'usage'::character varying, 'transfer_out'::character varying, 'transfer_in'::character varying, 'checkout'::character varying, 'return'::character varying, 'damage'::character varying, 'loss'::character varying, 'correction'::character varying, 'count_adjustment'::character varying, 'pick'::character varying, 'reversal'::character varying, 'import'::character varying, 'found'::character varying, 'expired'::character varying, 'spoiled'::character varying, 'spilled'::character varying, 'made_wrong'::character varying])::text[])))
);


--
-- Name: stock_movements_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_movements_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_movements_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_movements_id_seq OWNED BY public.stock_movements.id;


--
-- Name: stock_transactions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_transactions (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    kind character varying NOT NULL,
    idempotency_key character varying NOT NULL,
    request_fingerprint character varying NOT NULL,
    user_id bigint,
    note text,
    job_id bigint,
    source_type character varying,
    source_id bigint,
    reversal_of_id bigint,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT stock_transactions_kind_check CHECK (((kind)::text = ANY ((ARRAY['adjustment'::character varying, 'transfer'::character varying, 'receipt'::character varying, 'count'::character varying, 'checkout'::character varying, 'return'::character varying, 'pick'::character varying, 'import'::character varying, 'reversal'::character varying])::text[])))
);


--
-- Name: stock_transactions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_transactions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_transactions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_transactions_id_seq OWNED BY public.stock_transactions.id;


--
-- Name: support_grants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.support_grants (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    granted_by_id bigint NOT NULL,
    access character varying DEFAULT 'view'::character varying NOT NULL,
    note text,
    expires_at timestamp(6) without time zone NOT NULL,
    revoked_at timestamp(6) without time zone,
    revoked_by_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT support_grants_access_check CHECK (((access)::text = ANY ((ARRAY['view'::character varying, 'full'::character varying])::text[])))
);


--
-- Name: support_grants_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.support_grants_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: support_grants_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.support_grants_id_seq OWNED BY public.support_grants.id;


--
-- Name: support_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.support_sessions (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    support_grant_id bigint NOT NULL,
    user_id bigint NOT NULL,
    reason text NOT NULL,
    started_at timestamp(6) without time zone NOT NULL,
    ended_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: support_sessions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.support_sessions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: support_sessions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.support_sessions_id_seq OWNED BY public.support_sessions.id;


--
-- Name: sync_tombstones; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sync_tombstones (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    record_type character varying NOT NULL,
    record_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: sync_tombstones_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sync_tombstones_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sync_tombstones_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sync_tombstones_id_seq OWNED BY public.sync_tombstones.id;


--
-- Name: tags; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tags (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    name character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: tags_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tags_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tags_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tags_id_seq OWNED BY public.tags.id;


--
-- Name: units; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.units (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    name character varying NOT NULL,
    abbreviation character varying NOT NULL,
    decimal_places integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT units_decimal_places_check CHECK (((decimal_places >= 0) AND (decimal_places <= 4)))
);


--
-- Name: units_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.units_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: units_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.units_id_seq OWNED BY public.units.id;


--
-- Name: user_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_sessions (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    token_digest character varying NOT NULL,
    ip_address character varying,
    user_agent character varying,
    platform character varying,
    last_seen_at timestamp(6) without time zone,
    revoked_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: user_sessions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_sessions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_sessions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_sessions_id_seq OWNED BY public.user_sessions.id;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    email character varying NOT NULL,
    encrypted_password character varying DEFAULT ''::character varying NOT NULL,
    name character varying NOT NULL,
    reset_password_token character varying,
    reset_password_sent_at timestamp(6) without time zone,
    remember_created_at timestamp(6) without time zone,
    sign_in_count integer DEFAULT 0 NOT NULL,
    current_sign_in_at timestamp(6) without time zone,
    last_sign_in_at timestamp(6) without time zone,
    current_sign_in_ip character varying,
    last_sign_in_ip character varying,
    confirmation_token character varying,
    confirmed_at timestamp(6) without time zone,
    confirmation_sent_at timestamp(6) without time zone,
    unconfirmed_email character varying,
    failed_attempts integer DEFAULT 0 NOT NULL,
    unlock_token character varying,
    locked_at timestamp(6) without time zone,
    time_zone character varying,
    preferences jsonb DEFAULT '{}'::jsonb NOT NULL,
    last_organization_id bigint,
    staff boolean DEFAULT false NOT NULL,
    otp_secret text,
    otp_enabled_at timestamp(6) without time zone,
    otp_backup_code_digests character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    otp_last_used_step integer,
    deletion_requested_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    terms_accepted_at timestamp(6) without time zone,
    terms_version character varying,
    demo boolean DEFAULT false NOT NULL
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: vendors; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vendors (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    name character varying NOT NULL,
    contact_name character varying,
    email character varying,
    phone character varying,
    website character varying,
    address text,
    account_number character varying,
    lead_time_days integer,
    notes text,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: vendors_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.vendors_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: vendors_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.vendors_id_seq OWNED BY public.vendors.id;


--
-- Name: webhook_deliveries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.webhook_deliveries (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    webhook_endpoint_id bigint NOT NULL,
    event character varying NOT NULL,
    event_id character varying NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    response_code integer,
    last_error text,
    delivered_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT webhook_deliveries_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'delivered'::character varying, 'failed'::character varying])::text[])))
);


--
-- Name: webhook_deliveries_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.webhook_deliveries_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: webhook_deliveries_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.webhook_deliveries_id_seq OWNED BY public.webhook_deliveries.id;


--
-- Name: webhook_endpoints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.webhook_endpoints (
    id bigint NOT NULL,
    organization_id bigint NOT NULL,
    url character varying NOT NULL,
    secret text NOT NULL,
    events character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    active boolean DEFAULT true NOT NULL,
    consecutive_failures integer DEFAULT 0 NOT NULL,
    created_by_id bigint,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: webhook_endpoints_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.webhook_endpoints_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: webhook_endpoints_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.webhook_endpoints_id_seq OWNED BY public.webhook_endpoints.id;


--
-- Name: active_storage_attachments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments ALTER COLUMN id SET DEFAULT nextval('public.active_storage_attachments_id_seq'::regclass);


--
-- Name: active_storage_blobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_blobs ALTER COLUMN id SET DEFAULT nextval('public.active_storage_blobs_id_seq'::regclass);


--
-- Name: active_storage_variant_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records ALTER COLUMN id SET DEFAULT nextval('public.active_storage_variant_records_id_seq'::regclass);


--
-- Name: adjustment_requests id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests ALTER COLUMN id SET DEFAULT nextval('public.adjustment_requests_id_seq'::regclass);


--
-- Name: alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.alerts ALTER COLUMN id SET DEFAULT nextval('public.alerts_id_seq'::regclass);


--
-- Name: api_tokens id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_tokens ALTER COLUMN id SET DEFAULT nextval('public.api_tokens_id_seq'::regclass);


--
-- Name: audit_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events ALTER COLUMN id SET DEFAULT nextval('public.audit_events_id_seq'::regclass);


--
-- Name: categories id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories ALTER COLUMN id SET DEFAULT nextval('public.categories_id_seq'::regclass);


--
-- Name: checkout_returns id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkout_returns ALTER COLUMN id SET DEFAULT nextval('public.checkout_returns_id_seq'::regclass);


--
-- Name: checkouts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts ALTER COLUMN id SET DEFAULT nextval('public.checkouts_id_seq'::regclass);


--
-- Name: comments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comments ALTER COLUMN id SET DEFAULT nextval('public.comments_id_seq'::regclass);


--
-- Name: count_templates id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.count_templates ALTER COLUMN id SET DEFAULT nextval('public.count_templates_id_seq'::regclass);


--
-- Name: custom_field_definitions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.custom_field_definitions ALTER COLUMN id SET DEFAULT nextval('public.custom_field_definitions_id_seq'::regclass);


--
-- Name: exports id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exports ALTER COLUMN id SET DEFAULT nextval('public.exports_id_seq'::regclass);


--
-- Name: favorites id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.favorites ALTER COLUMN id SET DEFAULT nextval('public.favorites_id_seq'::regclass);


--
-- Name: folders id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.folders ALTER COLUMN id SET DEFAULT nextval('public.folders_id_seq'::regclass);


--
-- Name: import_rows id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.import_rows ALTER COLUMN id SET DEFAULT nextval('public.import_rows_id_seq'::regclass);


--
-- Name: imports id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.imports ALTER COLUMN id SET DEFAULT nextval('public.imports_id_seq'::regclass);


--
-- Name: invitations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invitations ALTER COLUMN id SET DEFAULT nextval('public.invitations_id_seq'::regclass);


--
-- Name: item_barcodes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_barcodes ALTER COLUMN id SET DEFAULT nextval('public.item_barcodes_id_seq'::regclass);


--
-- Name: item_groups id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_groups ALTER COLUMN id SET DEFAULT nextval('public.item_groups_id_seq'::regclass);


--
-- Name: item_packs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_packs ALTER COLUMN id SET DEFAULT nextval('public.item_packs_id_seq'::regclass);


--
-- Name: item_tags id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_tags ALTER COLUMN id SET DEFAULT nextval('public.item_tags_id_seq'::regclass);


--
-- Name: item_units id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_units ALTER COLUMN id SET DEFAULT nextval('public.item_units_id_seq'::regclass);


--
-- Name: items id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items ALTER COLUMN id SET DEFAULT nextval('public.items_id_seq'::regclass);


--
-- Name: jobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.jobs ALTER COLUMN id SET DEFAULT nextval('public.jobs_id_seq'::regclass);


--
-- Name: kit_lines id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kit_lines ALTER COLUMN id SET DEFAULT nextval('public.kit_lines_id_seq'::regclass);


--
-- Name: kits id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kits ALTER COLUMN id SET DEFAULT nextval('public.kits_id_seq'::regclass);


--
-- Name: locations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.locations ALTER COLUMN id SET DEFAULT nextval('public.locations_id_seq'::regclass);


--
-- Name: lots id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lots ALTER COLUMN id SET DEFAULT nextval('public.lots_id_seq'::regclass);


--
-- Name: membership_locations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_locations ALTER COLUMN id SET DEFAULT nextval('public.membership_locations_id_seq'::regclass);


--
-- Name: memberships id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships ALTER COLUMN id SET DEFAULT nextval('public.memberships_id_seq'::regclass);


--
-- Name: notifications id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications ALTER COLUMN id SET DEFAULT nextval('public.notifications_id_seq'::regclass);


--
-- Name: number_sequences id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.number_sequences ALTER COLUMN id SET DEFAULT nextval('public.number_sequences_id_seq'::regclass);


--
-- Name: offline_mutations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offline_mutations ALTER COLUMN id SET DEFAULT nextval('public.offline_mutations_id_seq'::regclass);


--
-- Name: organizations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations ALTER COLUMN id SET DEFAULT nextval('public.organizations_id_seq'::regclass);


--
-- Name: people id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.people ALTER COLUMN id SET DEFAULT nextval('public.people_id_seq'::regclass);


--
-- Name: pick_list_line_units id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_line_units ALTER COLUMN id SET DEFAULT nextval('public.pick_list_line_units_id_seq'::regclass);


--
-- Name: pick_list_lines id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_lines ALTER COLUMN id SET DEFAULT nextval('public.pick_list_lines_id_seq'::regclass);


--
-- Name: pick_lists id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_lists ALTER COLUMN id SET DEFAULT nextval('public.pick_lists_id_seq'::regclass);


--
-- Name: processed_webhook_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.processed_webhook_events ALTER COLUMN id SET DEFAULT nextval('public.processed_webhook_events_id_seq'::regclass);


--
-- Name: purchase_order_lines id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_order_lines ALTER COLUMN id SET DEFAULT nextval('public.purchase_order_lines_id_seq'::regclass);


--
-- Name: purchase_orders id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders ALTER COLUMN id SET DEFAULT nextval('public.purchase_orders_id_seq'::regclass);


--
-- Name: push_devices id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.push_devices ALTER COLUMN id SET DEFAULT nextval('public.push_devices_id_seq'::regclass);


--
-- Name: receipt_lines id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipt_lines ALTER COLUMN id SET DEFAULT nextval('public.receipt_lines_id_seq'::regclass);


--
-- Name: receipts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipts ALTER COLUMN id SET DEFAULT nextval('public.receipts_id_seq'::regclass);


--
-- Name: recent_views id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recent_views ALTER COLUMN id SET DEFAULT nextval('public.recent_views_id_seq'::regclass);


--
-- Name: reorder_levels id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_levels ALTER COLUMN id SET DEFAULT nextval('public.reorder_levels_id_seq'::regclass);


--
-- Name: reservations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservations ALTER COLUMN id SET DEFAULT nextval('public.reservations_id_seq'::regclass);


--
-- Name: roles id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles ALTER COLUMN id SET DEFAULT nextval('public.roles_id_seq'::regclass);


--
-- Name: sales_imports id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_imports ALTER COLUMN id SET DEFAULT nextval('public.sales_imports_id_seq'::regclass);


--
-- Name: saved_reports id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.saved_reports ALTER COLUMN id SET DEFAULT nextval('public.saved_reports_id_seq'::regclass);


--
-- Name: solid_errors id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_errors ALTER COLUMN id SET DEFAULT nextval('public.solid_errors_id_seq'::regclass);


--
-- Name: solid_errors_occurrences id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_errors_occurrences ALTER COLUMN id SET DEFAULT nextval('public.solid_errors_occurrences_id_seq'::regclass);


--
-- Name: stock_count_assignments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_assignments ALTER COLUMN id SET DEFAULT nextval('public.stock_count_assignments_id_seq'::regclass);


--
-- Name: stock_count_entries id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_entries ALTER COLUMN id SET DEFAULT nextval('public.stock_count_entries_id_seq'::regclass);


--
-- Name: stock_count_lines id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_lines ALTER COLUMN id SET DEFAULT nextval('public.stock_count_lines_id_seq'::regclass);


--
-- Name: stock_count_unknown_scans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_unknown_scans ALTER COLUMN id SET DEFAULT nextval('public.stock_count_unknown_scans_id_seq'::regclass);


--
-- Name: stock_counts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_counts ALTER COLUMN id SET DEFAULT nextval('public.stock_counts_id_seq'::regclass);


--
-- Name: stock_levels id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_levels ALTER COLUMN id SET DEFAULT nextval('public.stock_levels_id_seq'::regclass);


--
-- Name: stock_movements id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements ALTER COLUMN id SET DEFAULT nextval('public.stock_movements_id_seq'::regclass);


--
-- Name: stock_transactions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_transactions ALTER COLUMN id SET DEFAULT nextval('public.stock_transactions_id_seq'::regclass);


--
-- Name: support_grants id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_grants ALTER COLUMN id SET DEFAULT nextval('public.support_grants_id_seq'::regclass);


--
-- Name: support_sessions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_sessions ALTER COLUMN id SET DEFAULT nextval('public.support_sessions_id_seq'::regclass);


--
-- Name: sync_tombstones id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sync_tombstones ALTER COLUMN id SET DEFAULT nextval('public.sync_tombstones_id_seq'::regclass);


--
-- Name: tags id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tags ALTER COLUMN id SET DEFAULT nextval('public.tags_id_seq'::regclass);


--
-- Name: units id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.units ALTER COLUMN id SET DEFAULT nextval('public.units_id_seq'::regclass);


--
-- Name: user_sessions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sessions ALTER COLUMN id SET DEFAULT nextval('public.user_sessions_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: vendors id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vendors ALTER COLUMN id SET DEFAULT nextval('public.vendors_id_seq'::regclass);


--
-- Name: webhook_deliveries id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_deliveries ALTER COLUMN id SET DEFAULT nextval('public.webhook_deliveries_id_seq'::regclass);


--
-- Name: webhook_endpoints id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_endpoints ALTER COLUMN id SET DEFAULT nextval('public.webhook_endpoints_id_seq'::regclass);


--
-- Name: active_storage_attachments active_storage_attachments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT active_storage_attachments_pkey PRIMARY KEY (id);


--
-- Name: active_storage_blobs active_storage_blobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_blobs
    ADD CONSTRAINT active_storage_blobs_pkey PRIMARY KEY (id);


--
-- Name: active_storage_variant_records active_storage_variant_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records
    ADD CONSTRAINT active_storage_variant_records_pkey PRIMARY KEY (id);


--
-- Name: adjustment_requests adjustment_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests
    ADD CONSTRAINT adjustment_requests_pkey PRIMARY KEY (id);


--
-- Name: alerts alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.alerts
    ADD CONSTRAINT alerts_pkey PRIMARY KEY (id);


--
-- Name: api_tokens api_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_tokens
    ADD CONSTRAINT api_tokens_pkey PRIMARY KEY (id);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: audit_events audit_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events
    ADD CONSTRAINT audit_events_pkey PRIMARY KEY (id);


--
-- Name: categories categories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_pkey PRIMARY KEY (id);


--
-- Name: checkout_returns checkout_returns_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkout_returns
    ADD CONSTRAINT checkout_returns_pkey PRIMARY KEY (id);


--
-- Name: checkouts checkouts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT checkouts_pkey PRIMARY KEY (id);


--
-- Name: comments comments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comments
    ADD CONSTRAINT comments_pkey PRIMARY KEY (id);


--
-- Name: count_templates count_templates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.count_templates
    ADD CONSTRAINT count_templates_pkey PRIMARY KEY (id);


--
-- Name: custom_field_definitions custom_field_definitions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.custom_field_definitions
    ADD CONSTRAINT custom_field_definitions_pkey PRIMARY KEY (id);


--
-- Name: exports exports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exports
    ADD CONSTRAINT exports_pkey PRIMARY KEY (id);


--
-- Name: favorites favorites_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.favorites
    ADD CONSTRAINT favorites_pkey PRIMARY KEY (id);


--
-- Name: folders folders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.folders
    ADD CONSTRAINT folders_pkey PRIMARY KEY (id);


--
-- Name: import_rows import_rows_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.import_rows
    ADD CONSTRAINT import_rows_pkey PRIMARY KEY (id);


--
-- Name: imports imports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.imports
    ADD CONSTRAINT imports_pkey PRIMARY KEY (id);


--
-- Name: invitations invitations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invitations
    ADD CONSTRAINT invitations_pkey PRIMARY KEY (id);


--
-- Name: item_barcodes item_barcodes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_barcodes
    ADD CONSTRAINT item_barcodes_pkey PRIMARY KEY (id);


--
-- Name: item_groups item_groups_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_groups
    ADD CONSTRAINT item_groups_pkey PRIMARY KEY (id);


--
-- Name: item_packs item_packs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_packs
    ADD CONSTRAINT item_packs_pkey PRIMARY KEY (id);


--
-- Name: item_tags item_tags_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_tags
    ADD CONSTRAINT item_tags_pkey PRIMARY KEY (id);


--
-- Name: item_units item_units_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_units
    ADD CONSTRAINT item_units_pkey PRIMARY KEY (id);


--
-- Name: items items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT items_pkey PRIMARY KEY (id);


--
-- Name: jobs jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.jobs
    ADD CONSTRAINT jobs_pkey PRIMARY KEY (id);


--
-- Name: kit_lines kit_lines_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kit_lines
    ADD CONSTRAINT kit_lines_pkey PRIMARY KEY (id);


--
-- Name: kits kits_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kits
    ADD CONSTRAINT kits_pkey PRIMARY KEY (id);


--
-- Name: locations locations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.locations
    ADD CONSTRAINT locations_pkey PRIMARY KEY (id);


--
-- Name: lots lots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lots
    ADD CONSTRAINT lots_pkey PRIMARY KEY (id);


--
-- Name: membership_locations membership_locations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_locations
    ADD CONSTRAINT membership_locations_pkey PRIMARY KEY (id);


--
-- Name: memberships memberships_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT memberships_pkey PRIMARY KEY (id);


--
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);


--
-- Name: number_sequences number_sequences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.number_sequences
    ADD CONSTRAINT number_sequences_pkey PRIMARY KEY (id);


--
-- Name: offline_mutations offline_mutations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offline_mutations
    ADD CONSTRAINT offline_mutations_pkey PRIMARY KEY (id);


--
-- Name: organizations organizations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT organizations_pkey PRIMARY KEY (id);


--
-- Name: people people_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.people
    ADD CONSTRAINT people_pkey PRIMARY KEY (id);


--
-- Name: pick_list_line_units pick_list_line_units_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_line_units
    ADD CONSTRAINT pick_list_line_units_pkey PRIMARY KEY (id);


--
-- Name: pick_list_lines pick_list_lines_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_lines
    ADD CONSTRAINT pick_list_lines_pkey PRIMARY KEY (id);


--
-- Name: pick_lists pick_lists_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_lists
    ADD CONSTRAINT pick_lists_pkey PRIMARY KEY (id);


--
-- Name: processed_webhook_events processed_webhook_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.processed_webhook_events
    ADD CONSTRAINT processed_webhook_events_pkey PRIMARY KEY (id);


--
-- Name: purchase_order_lines purchase_order_lines_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_order_lines
    ADD CONSTRAINT purchase_order_lines_pkey PRIMARY KEY (id);


--
-- Name: purchase_orders purchase_orders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT purchase_orders_pkey PRIMARY KEY (id);


--
-- Name: push_devices push_devices_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.push_devices
    ADD CONSTRAINT push_devices_pkey PRIMARY KEY (id);


--
-- Name: receipt_lines receipt_lines_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipt_lines
    ADD CONSTRAINT receipt_lines_pkey PRIMARY KEY (id);


--
-- Name: receipts receipts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipts
    ADD CONSTRAINT receipts_pkey PRIMARY KEY (id);


--
-- Name: recent_views recent_views_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recent_views
    ADD CONSTRAINT recent_views_pkey PRIMARY KEY (id);


--
-- Name: reorder_levels reorder_levels_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_levels
    ADD CONSTRAINT reorder_levels_pkey PRIMARY KEY (id);


--
-- Name: reservations reservations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservations
    ADD CONSTRAINT reservations_pkey PRIMARY KEY (id);


--
-- Name: roles roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_pkey PRIMARY KEY (id);


--
-- Name: sales_imports sales_imports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_imports
    ADD CONSTRAINT sales_imports_pkey PRIMARY KEY (id);


--
-- Name: saved_reports saved_reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.saved_reports
    ADD CONSTRAINT saved_reports_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: solid_errors_occurrences solid_errors_occurrences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_errors_occurrences
    ADD CONSTRAINT solid_errors_occurrences_pkey PRIMARY KEY (id);


--
-- Name: solid_errors solid_errors_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_errors
    ADD CONSTRAINT solid_errors_pkey PRIMARY KEY (id);


--
-- Name: stock_count_assignments stock_count_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_assignments
    ADD CONSTRAINT stock_count_assignments_pkey PRIMARY KEY (id);


--
-- Name: stock_count_entries stock_count_entries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_entries
    ADD CONSTRAINT stock_count_entries_pkey PRIMARY KEY (id);


--
-- Name: stock_count_lines stock_count_lines_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_lines
    ADD CONSTRAINT stock_count_lines_pkey PRIMARY KEY (id);


--
-- Name: stock_count_unknown_scans stock_count_unknown_scans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_unknown_scans
    ADD CONSTRAINT stock_count_unknown_scans_pkey PRIMARY KEY (id);


--
-- Name: stock_counts stock_counts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_counts
    ADD CONSTRAINT stock_counts_pkey PRIMARY KEY (id);


--
-- Name: stock_levels stock_levels_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_levels
    ADD CONSTRAINT stock_levels_pkey PRIMARY KEY (id);


--
-- Name: stock_movements stock_movements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT stock_movements_pkey PRIMARY KEY (id);


--
-- Name: stock_transactions stock_transactions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_transactions
    ADD CONSTRAINT stock_transactions_pkey PRIMARY KEY (id);


--
-- Name: support_grants support_grants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_grants
    ADD CONSTRAINT support_grants_pkey PRIMARY KEY (id);


--
-- Name: support_sessions support_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_sessions
    ADD CONSTRAINT support_sessions_pkey PRIMARY KEY (id);


--
-- Name: sync_tombstones sync_tombstones_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sync_tombstones
    ADD CONSTRAINT sync_tombstones_pkey PRIMARY KEY (id);


--
-- Name: tags tags_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tags
    ADD CONSTRAINT tags_pkey PRIMARY KEY (id);


--
-- Name: units units_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.units
    ADD CONSTRAINT units_pkey PRIMARY KEY (id);


--
-- Name: user_sessions user_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sessions
    ADD CONSTRAINT user_sessions_pkey PRIMARY KEY (id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: vendors vendors_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vendors
    ADD CONSTRAINT vendors_pkey PRIMARY KEY (id);


--
-- Name: webhook_deliveries webhook_deliveries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_deliveries
    ADD CONSTRAINT webhook_deliveries_pkey PRIMARY KEY (id);


--
-- Name: webhook_endpoints webhook_endpoints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_endpoints
    ADD CONSTRAINT webhook_endpoints_pkey PRIMARY KEY (id);


--
-- Name: idx_on_organization_id_item_id_created_at_639f6ca50e; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_organization_id_item_id_created_at_639f6ca50e ON public.stock_movements USING btree (organization_id, item_id, created_at);


--
-- Name: idx_on_organization_id_location_id_created_at_e65c955ab8; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_organization_id_location_id_created_at_e65c955ab8 ON public.stock_movements USING btree (organization_id, location_id, created_at);


--
-- Name: idx_on_organization_id_requested_by_id_created_at_587db93f54; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_organization_id_requested_by_id_created_at_587db93f54 ON public.adjustment_requests USING btree (organization_id, requested_by_id, created_at);


--
-- Name: idx_on_organization_id_status_created_at_777fa97baa; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_organization_id_status_created_at_777fa97baa ON public.adjustment_requests USING btree (organization_id, status, created_at);


--
-- Name: idx_on_organization_id_stock_transaction_id_c41f58f08f; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_organization_id_stock_transaction_id_c41f58f08f ON public.stock_movements USING btree (organization_id, stock_transaction_id);


--
-- Name: idx_on_organization_id_user_id_created_at_2f10bd0849; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_organization_id_user_id_created_at_2f10bd0849 ON public.audit_events USING btree (organization_id, user_id, created_at);


--
-- Name: idx_on_organization_id_user_id_created_at_f68637d2a3; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_organization_id_user_id_created_at_f68637d2a3 ON public.offline_mutations USING btree (organization_id, user_id, created_at);


--
-- Name: idx_on_organization_id_user_id_viewed_at_d6df8ead29; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_organization_id_user_id_viewed_at_d6df8ead29 ON public.recent_views USING btree (organization_id, user_id, viewed_at);


--
-- Name: idx_on_pick_list_line_id_item_unit_id_a6bc4dff95; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_on_pick_list_line_id_item_unit_id_a6bc4dff95 ON public.pick_list_line_units USING btree (pick_list_line_id, item_unit_id);


--
-- Name: idx_on_stock_count_line_id_round_recorded_at_e6480f5dd1; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_stock_count_line_id_round_recorded_at_e6480f5dd1 ON public.stock_count_entries USING btree (stock_count_line_id, round, recorded_at);


--
-- Name: index_active_storage_attachments_on_blob_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_active_storage_attachments_on_blob_id ON public.active_storage_attachments USING btree (blob_id);


--
-- Name: index_active_storage_attachments_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_attachments_uniqueness ON public.active_storage_attachments USING btree (record_type, record_id, name, blob_id);


--
-- Name: index_active_storage_blobs_on_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_blobs_on_key ON public.active_storage_blobs USING btree (key);


--
-- Name: index_active_storage_variant_records_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_variant_records_uniqueness ON public.active_storage_variant_records USING btree (blob_id, variation_digest);


--
-- Name: index_adjustment_requests_idempotency; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_adjustment_requests_idempotency ON public.adjustment_requests USING btree (organization_id, idempotency_key);


--
-- Name: index_adjustment_requests_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_adjustment_requests_on_organization_id_and_id ON public.adjustment_requests USING btree (organization_id, id);


--
-- Name: index_adjustment_requests_on_organization_id_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_adjustment_requests_on_organization_id_and_number ON public.adjustment_requests USING btree (organization_id, number);


--
-- Name: index_adjustment_requests_pending_by_item; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_adjustment_requests_pending_by_item ON public.adjustment_requests USING btree (organization_id, item_id) WHERE ((status)::text = 'pending'::text);


--
-- Name: index_alerts_on_organization_id_and_status_and_triggered_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_alerts_on_organization_id_and_status_and_triggered_at ON public.alerts USING btree (organization_id, status, triggered_at);


--
-- Name: index_alerts_open_dedupe; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_alerts_open_dedupe ON public.alerts USING btree (organization_id, dedupe_key) WHERE ((status)::text = 'open'::text);


--
-- Name: index_api_tokens_on_organization_id_and_device_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_api_tokens_on_organization_id_and_device_id ON public.api_tokens USING btree (organization_id, device_id) WHERE (device_id IS NOT NULL);


--
-- Name: index_api_tokens_on_organization_id_and_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_api_tokens_on_organization_id_and_user_id ON public.api_tokens USING btree (organization_id, user_id);


--
-- Name: index_api_tokens_on_token_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_api_tokens_on_token_digest ON public.api_tokens USING btree (token_digest);


--
-- Name: index_api_tokens_on_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_api_tokens_on_user_id ON public.api_tokens USING btree (user_id);


--
-- Name: index_audit_events_on_auditable; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_audit_events_on_auditable ON public.audit_events USING btree (organization_id, auditable_type, auditable_id);


--
-- Name: index_audit_events_on_organization_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_audit_events_on_organization_id_and_created_at ON public.audit_events USING btree (organization_id, created_at);


--
-- Name: index_categories_on_org_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_categories_on_org_lower_name ON public.categories USING btree (organization_id, lower((name)::text));


--
-- Name: index_categories_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_categories_on_organization_id_and_id ON public.categories USING btree (organization_id, id);


--
-- Name: index_checkout_returns_on_organization_id_and_checkout_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_checkout_returns_on_organization_id_and_checkout_id ON public.checkout_returns USING btree (organization_id, checkout_id);


--
-- Name: index_checkouts_on_lot_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_checkouts_on_lot_id ON public.checkouts USING btree (lot_id);


--
-- Name: index_checkouts_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_checkouts_on_organization_id_and_id ON public.checkouts USING btree (organization_id, id);


--
-- Name: index_checkouts_on_organization_id_and_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_checkouts_on_organization_id_and_item_id ON public.checkouts USING btree (organization_id, item_id);


--
-- Name: index_checkouts_on_organization_id_and_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_checkouts_on_organization_id_and_job_id ON public.checkouts USING btree (organization_id, job_id);


--
-- Name: index_checkouts_on_organization_id_and_person_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_checkouts_on_organization_id_and_person_id ON public.checkouts USING btree (organization_id, person_id);


--
-- Name: index_checkouts_on_organization_id_and_status_and_due_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_checkouts_on_organization_id_and_status_and_due_at ON public.checkouts USING btree (organization_id, status, due_at);


--
-- Name: index_comments_on_commentable; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_comments_on_commentable ON public.comments USING btree (organization_id, commentable_type, commentable_id, created_at);


--
-- Name: index_count_templates_on_active_and_next_run_on; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_count_templates_on_active_and_next_run_on ON public.count_templates USING btree (active, next_run_on);


--
-- Name: index_count_templates_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_count_templates_on_organization_id_and_id ON public.count_templates USING btree (organization_id, id);


--
-- Name: index_custom_field_definitions_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_custom_field_definitions_on_organization_id_and_id ON public.custom_field_definitions USING btree (organization_id, id);


--
-- Name: index_custom_fields_on_org_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_custom_fields_on_org_lower_name ON public.custom_field_definitions USING btree (organization_id, lower((name)::text));


--
-- Name: index_exports_on_organization_id_and_user_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_exports_on_organization_id_and_user_id_and_created_at ON public.exports USING btree (organization_id, user_id, created_at);


--
-- Name: index_favorites_on_organization_id_and_user_id_and_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_favorites_on_organization_id_and_user_id_and_item_id ON public.favorites USING btree (organization_id, user_id, item_id);


--
-- Name: index_folders_on_ancestor_ids; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_folders_on_ancestor_ids ON public.folders USING gin (ancestor_ids);


--
-- Name: index_folders_on_org_parent_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_folders_on_org_parent_lower_name ON public.folders USING btree (organization_id, parent_id, lower((name)::text)) NULLS NOT DISTINCT;


--
-- Name: index_folders_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_folders_on_organization_id_and_id ON public.folders USING btree (organization_id, id);


--
-- Name: index_import_rows_on_import_id_and_row_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_import_rows_on_import_id_and_row_number ON public.import_rows USING btree (import_id, row_number);


--
-- Name: index_import_rows_on_import_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_import_rows_on_import_id_and_status ON public.import_rows USING btree (import_id, status);


--
-- Name: index_imports_on_organization_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_imports_on_organization_id_and_created_at ON public.imports USING btree (organization_id, created_at);


--
-- Name: index_invitations_on_accepted_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_invitations_on_accepted_by_id ON public.invitations USING btree (accepted_by_id);


--
-- Name: index_invitations_on_invited_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_invitations_on_invited_by_id ON public.invitations USING btree (invited_by_id);


--
-- Name: index_invitations_on_organization_id_and_email; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_invitations_on_organization_id_and_email ON public.invitations USING btree (organization_id, email);


--
-- Name: index_invitations_on_token_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_invitations_on_token_digest ON public.invitations USING btree (token_digest);


--
-- Name: index_item_barcodes_on_organization_id_and_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_item_barcodes_on_organization_id_and_item_id ON public.item_barcodes USING btree (organization_id, item_id);


--
-- Name: index_item_barcodes_on_organization_id_and_lookup_value; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_item_barcodes_on_organization_id_and_lookup_value ON public.item_barcodes USING btree (organization_id, lookup_value);


--
-- Name: index_item_groups_on_org_and_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_item_groups_on_org_and_lower_name ON public.item_groups USING btree (organization_id, lower((name)::text));


--
-- Name: index_item_groups_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_item_groups_on_organization_id_and_id ON public.item_groups USING btree (organization_id, id);


--
-- Name: index_item_packs_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_item_packs_on_organization_id_and_id ON public.item_packs USING btree (organization_id, id);


--
-- Name: index_item_packs_one_for_ordering; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_item_packs_one_for_ordering ON public.item_packs USING btree (organization_id, item_id) WHERE for_ordering;


--
-- Name: index_item_packs_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_item_packs_uniqueness ON public.item_packs USING btree (organization_id, item_id, lower((name)::text));


--
-- Name: index_item_tags_on_item_id_and_tag_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_item_tags_on_item_id_and_tag_id ON public.item_tags USING btree (item_id, tag_id);


--
-- Name: index_item_tags_on_organization_id_and_tag_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_item_tags_on_organization_id_and_tag_id ON public.item_tags USING btree (organization_id, tag_id);


--
-- Name: index_item_units_on_org_item_lower_serial; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_item_units_on_org_item_lower_serial ON public.item_units USING btree (organization_id, item_id, lower((serial_number)::text));


--
-- Name: index_item_units_on_org_lower_serial; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_item_units_on_org_lower_serial ON public.item_units USING btree (organization_id, lower((serial_number)::text));


--
-- Name: index_item_units_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_item_units_on_organization_id_and_id ON public.item_units USING btree (organization_id, id);


--
-- Name: index_item_units_on_organization_id_and_location_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_item_units_on_organization_id_and_location_id ON public.item_units USING btree (organization_id, location_id);


--
-- Name: index_item_units_on_organization_id_and_maintenance_due_on; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_item_units_on_organization_id_and_maintenance_due_on ON public.item_units USING btree (organization_id, maintenance_due_on) WHERE (maintenance_due_on IS NOT NULL);


--
-- Name: index_items_on_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_items_on_code ON public.items USING btree (code);


--
-- Name: index_items_on_custom_fields; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_items_on_custom_fields ON public.items USING gin (custom_fields);


--
-- Name: index_items_on_name_trgm; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_items_on_name_trgm ON public.items USING gin (name public.gin_trgm_ops);


--
-- Name: index_items_on_org_lower_sku; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_items_on_org_lower_sku ON public.items USING btree (organization_id, lower((sku)::text)) WHERE ((sku IS NOT NULL) AND ((sku)::text <> ''::text));


--
-- Name: index_items_on_organization_id_and_category_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_items_on_organization_id_and_category_id ON public.items USING btree (organization_id, category_id);


--
-- Name: index_items_on_organization_id_and_folder_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_items_on_organization_id_and_folder_id ON public.items USING btree (organization_id, folder_id);


--
-- Name: index_items_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_items_on_organization_id_and_id ON public.items USING btree (organization_id, id);


--
-- Name: index_items_on_organization_id_and_item_group_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_items_on_organization_id_and_item_group_id ON public.items USING btree (organization_id, item_group_id) WHERE (item_group_id IS NOT NULL);


--
-- Name: index_items_on_organization_id_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_items_on_organization_id_and_number ON public.items USING btree (organization_id, number);


--
-- Name: index_items_on_organization_id_and_updated_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_items_on_organization_id_and_updated_at ON public.items USING btree (organization_id, updated_at);


--
-- Name: index_items_on_organization_id_and_vendor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_items_on_organization_id_and_vendor_id ON public.items USING btree (organization_id, vendor_id);


--
-- Name: index_items_on_part_numbers; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_items_on_part_numbers ON public.items USING gin (part_numbers);


--
-- Name: index_items_on_search_vector; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_items_on_search_vector ON public.items USING gin (search_vector);


--
-- Name: index_jobs_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_jobs_on_organization_id_and_id ON public.jobs USING btree (organization_id, id);


--
-- Name: index_jobs_on_organization_id_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_jobs_on_organization_id_and_number ON public.jobs USING btree (organization_id, number);


--
-- Name: index_jobs_on_organization_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_jobs_on_organization_id_and_status ON public.jobs USING btree (organization_id, status);


--
-- Name: index_kit_lines_on_kit_id_and_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_kit_lines_on_kit_id_and_item_id ON public.kit_lines USING btree (kit_id, item_id);


--
-- Name: index_kit_lines_on_organization_id_and_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_kit_lines_on_organization_id_and_item_id ON public.kit_lines USING btree (organization_id, item_id);


--
-- Name: index_kits_on_org_and_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_kits_on_org_and_lower_name ON public.kits USING btree (organization_id, lower((name)::text)) WHERE (archived_at IS NULL);


--
-- Name: index_kits_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_kits_on_organization_id_and_id ON public.kits USING btree (organization_id, id);


--
-- Name: index_locations_on_ancestor_ids; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_locations_on_ancestor_ids ON public.locations USING gin (ancestor_ids);


--
-- Name: index_locations_on_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_locations_on_code ON public.locations USING btree (code);


--
-- Name: index_locations_on_org_parent_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_locations_on_org_parent_lower_name ON public.locations USING btree (organization_id, parent_id, lower((name)::text)) NULLS NOT DISTINCT;


--
-- Name: index_locations_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_locations_on_organization_id_and_id ON public.locations USING btree (organization_id, id);


--
-- Name: index_lots_on_org_item_lower_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_lots_on_org_item_lower_number ON public.lots USING btree (organization_id, item_id, lower((number)::text));


--
-- Name: index_lots_on_organization_id_and_expires_on; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_lots_on_organization_id_and_expires_on ON public.lots USING btree (organization_id, expires_on);


--
-- Name: index_lots_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_lots_on_organization_id_and_id ON public.lots USING btree (organization_id, id);


--
-- Name: index_membership_locations_on_membership_id_and_location_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_membership_locations_on_membership_id_and_location_id ON public.membership_locations USING btree (membership_id, location_id);


--
-- Name: index_memberships_on_invited_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_memberships_on_invited_by_id ON public.memberships USING btree (invited_by_id);


--
-- Name: index_memberships_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_memberships_on_organization_id_and_id ON public.memberships USING btree (organization_id, id);


--
-- Name: index_memberships_on_organization_id_and_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_memberships_on_organization_id_and_user_id ON public.memberships USING btree (organization_id, user_id);


--
-- Name: index_memberships_on_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_memberships_on_user_id ON public.memberships USING btree (user_id);


--
-- Name: index_notifications_on_user_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_notifications_on_user_id_and_created_at ON public.notifications USING btree (user_id, created_at);


--
-- Name: index_notifications_on_user_id_and_organization_id_and_read_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_notifications_on_user_id_and_organization_id_and_read_at ON public.notifications USING btree (user_id, organization_id, read_at);


--
-- Name: index_notifications_once_per_alert; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_notifications_once_per_alert ON public.notifications USING btree (organization_id, alert_id, user_id) WHERE (alert_id IS NOT NULL);


--
-- Name: index_number_sequences_on_organization_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_number_sequences_on_organization_id_and_key ON public.number_sequences USING btree (organization_id, key);


--
-- Name: index_offline_mutations_idempotency; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_offline_mutations_idempotency ON public.offline_mutations USING btree (organization_id, client_operation_id);


--
-- Name: index_organizations_on_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_organizations_on_slug ON public.organizations USING btree (slug);


--
-- Name: index_organizations_on_stripe_customer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_organizations_on_stripe_customer_id ON public.organizations USING btree (stripe_customer_id) WHERE (stripe_customer_id IS NOT NULL);


--
-- Name: index_people_on_org_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_people_on_org_lower_name ON public.people USING btree (organization_id, lower((name)::text));


--
-- Name: index_people_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_people_on_organization_id_and_id ON public.people USING btree (organization_id, id);


--
-- Name: index_people_on_organization_id_and_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_people_on_organization_id_and_user_id ON public.people USING btree (organization_id, user_id) WHERE (user_id IS NOT NULL);


--
-- Name: index_pick_list_line_units_on_organization_id_and_item_unit_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pick_list_line_units_on_organization_id_and_item_unit_id ON public.pick_list_line_units USING btree (organization_id, item_unit_id);


--
-- Name: index_pick_list_lines_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_pick_list_lines_on_organization_id_and_id ON public.pick_list_lines USING btree (organization_id, id);


--
-- Name: index_pick_list_lines_on_organization_id_and_lot_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pick_list_lines_on_organization_id_and_lot_id ON public.pick_list_lines USING btree (organization_id, lot_id) WHERE (lot_id IS NOT NULL);


--
-- Name: index_pick_list_lines_on_pick_list_id_and_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pick_list_lines_on_pick_list_id_and_position ON public.pick_list_lines USING btree (pick_list_id, "position");


--
-- Name: index_pick_lists_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_pick_lists_on_organization_id_and_id ON public.pick_lists USING btree (organization_id, id);


--
-- Name: index_pick_lists_on_organization_id_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_pick_lists_on_organization_id_and_number ON public.pick_lists USING btree (organization_id, number);


--
-- Name: index_pick_lists_on_organization_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pick_lists_on_organization_id_and_status ON public.pick_lists USING btree (organization_id, status);


--
-- Name: index_processed_webhook_events_on_provider_and_event_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_processed_webhook_events_on_provider_and_event_id ON public.processed_webhook_events USING btree (provider, event_id);


--
-- Name: index_purchase_order_lines_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_purchase_order_lines_on_organization_id_and_id ON public.purchase_order_lines USING btree (organization_id, id);


--
-- Name: index_purchase_order_lines_on_organization_id_and_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_purchase_order_lines_on_organization_id_and_item_id ON public.purchase_order_lines USING btree (organization_id, item_id);


--
-- Name: index_purchase_order_lines_on_purchase_order_id_and_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_purchase_order_lines_on_purchase_order_id_and_position ON public.purchase_order_lines USING btree (purchase_order_id, "position");


--
-- Name: index_purchase_orders_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_purchase_orders_on_organization_id_and_id ON public.purchase_orders USING btree (organization_id, id);


--
-- Name: index_purchase_orders_on_organization_id_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_purchase_orders_on_organization_id_and_number ON public.purchase_orders USING btree (organization_id, number);


--
-- Name: index_purchase_orders_on_organization_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_purchase_orders_on_organization_id_and_status ON public.purchase_orders USING btree (organization_id, status);


--
-- Name: index_purchase_orders_on_organization_id_and_stock_count_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_purchase_orders_on_organization_id_and_stock_count_id ON public.purchase_orders USING btree (organization_id, stock_count_id) WHERE (stock_count_id IS NOT NULL);


--
-- Name: index_push_devices_on_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_push_devices_on_token ON public.push_devices USING btree (token);


--
-- Name: index_push_devices_on_user_id_and_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_push_devices_on_user_id_and_organization_id ON public.push_devices USING btree (user_id, organization_id);


--
-- Name: index_receipt_lines_on_organization_id_and_receipt_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_receipt_lines_on_organization_id_and_receipt_id ON public.receipt_lines USING btree (organization_id, receipt_id);


--
-- Name: index_receipts_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_receipts_on_organization_id_and_id ON public.receipts USING btree (organization_id, id);


--
-- Name: index_receipts_on_organization_id_and_idempotency_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_receipts_on_organization_id_and_idempotency_key ON public.receipts USING btree (organization_id, idempotency_key);


--
-- Name: index_receipts_on_organization_id_and_purchase_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_receipts_on_organization_id_and_purchase_order_id ON public.receipts USING btree (organization_id, purchase_order_id);


--
-- Name: index_recent_views_on_organization_id_and_user_id_and_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_recent_views_on_organization_id_and_user_id_and_item_id ON public.recent_views USING btree (organization_id, user_id, item_id);


--
-- Name: index_reorder_levels_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_reorder_levels_on_organization_id_and_id ON public.reorder_levels USING btree (organization_id, id);


--
-- Name: index_reorder_levels_on_organization_id_and_location_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_reorder_levels_on_organization_id_and_location_id ON public.reorder_levels USING btree (organization_id, location_id);


--
-- Name: index_reorder_levels_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_reorder_levels_uniqueness ON public.reorder_levels USING btree (organization_id, item_id, location_id);


--
-- Name: index_reservations_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_reservations_active ON public.reservations USING btree (organization_id, item_id, location_id) WHERE ((status)::text = 'active'::text);


--
-- Name: index_reservations_on_organization_id_and_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_reservations_on_organization_id_and_job_id ON public.reservations USING btree (organization_id, job_id);


--
-- Name: index_reservations_on_organization_id_and_pick_list_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_reservations_on_organization_id_and_pick_list_id ON public.reservations USING btree (organization_id, pick_list_id);


--
-- Name: index_roles_on_org_and_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_roles_on_org_and_lower_name ON public.roles USING btree (organization_id, lower((name)::text));


--
-- Name: index_roles_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_roles_on_organization_id_and_id ON public.roles USING btree (organization_id, id);


--
-- Name: index_roles_on_organization_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_roles_on_organization_id_and_key ON public.roles USING btree (organization_id, key);


--
-- Name: index_sales_imports_on_organization_id_and_checksum; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sales_imports_on_organization_id_and_checksum ON public.sales_imports USING btree (organization_id, checksum);


--
-- Name: index_sales_imports_on_organization_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sales_imports_on_organization_id_and_created_at ON public.sales_imports USING btree (organization_id, created_at);


--
-- Name: index_sales_imports_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_sales_imports_on_organization_id_and_id ON public.sales_imports USING btree (organization_id, id);


--
-- Name: index_sales_imports_on_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sales_imports_on_user_id ON public.sales_imports USING btree (user_id);


--
-- Name: index_saved_reports_on_organization_id_and_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_saved_reports_on_organization_id_and_user_id ON public.saved_reports USING btree (organization_id, user_id);


--
-- Name: index_solid_errors_occurrences_on_error_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_errors_occurrences_on_error_id ON public.solid_errors_occurrences USING btree (error_id);


--
-- Name: index_solid_errors_on_fingerprint; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_errors_on_fingerprint ON public.solid_errors USING btree (fingerprint);


--
-- Name: index_solid_errors_on_resolved_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_errors_on_resolved_at ON public.solid_errors USING btree (resolved_at);


--
-- Name: index_stock_count_assignments_on_organization_id_and_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_count_assignments_on_organization_id_and_user_id ON public.stock_count_assignments USING btree (organization_id, user_id);


--
-- Name: index_stock_count_assignments_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_count_assignments_uniqueness ON public.stock_count_assignments USING btree (stock_count_id, user_id, location_id) NULLS NOT DISTINCT;


--
-- Name: index_stock_count_entries_idempotency; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_count_entries_idempotency ON public.stock_count_entries USING btree (organization_id, client_uuid);


--
-- Name: index_stock_count_entries_on_stock_count_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_count_entries_on_stock_count_id_and_created_at ON public.stock_count_entries USING btree (stock_count_id, created_at);


--
-- Name: index_stock_count_lines_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_count_lines_on_organization_id_and_id ON public.stock_count_lines USING btree (organization_id, id);


--
-- Name: index_stock_count_lines_on_stock_count_id_and_location_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_count_lines_on_stock_count_id_and_location_id ON public.stock_count_lines USING btree (stock_count_id, location_id);


--
-- Name: index_stock_count_lines_on_stock_count_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_count_lines_on_stock_count_id_and_status ON public.stock_count_lines USING btree (stock_count_id, status);


--
-- Name: index_stock_count_lines_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_count_lines_uniqueness ON public.stock_count_lines USING btree (stock_count_id, item_id, location_id, lot_id) NULLS NOT DISTINCT;


--
-- Name: index_stock_count_unknown_scans_on_stock_count_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_count_unknown_scans_on_stock_count_id_and_status ON public.stock_count_unknown_scans USING btree (stock_count_id, status);


--
-- Name: index_stock_counts_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_counts_on_organization_id_and_id ON public.stock_counts USING btree (organization_id, id);


--
-- Name: index_stock_counts_on_organization_id_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_counts_on_organization_id_and_number ON public.stock_counts USING btree (organization_id, number);


--
-- Name: index_stock_counts_on_organization_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_counts_on_organization_id_and_status ON public.stock_counts USING btree (organization_id, status);


--
-- Name: index_stock_levels_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_levels_on_organization_id_and_id ON public.stock_levels USING btree (organization_id, id);


--
-- Name: index_stock_levels_on_organization_id_and_location_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_levels_on_organization_id_and_location_id ON public.stock_levels USING btree (organization_id, location_id);


--
-- Name: index_stock_levels_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_levels_uniqueness ON public.stock_levels USING btree (organization_id, item_id, location_id, lot_id) NULLS NOT DISTINCT;


--
-- Name: index_stock_movements_on_organization_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_movements_on_organization_id_and_created_at ON public.stock_movements USING btree (organization_id, created_at);


--
-- Name: index_stock_movements_on_organization_id_and_item_unit_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_movements_on_organization_id_and_item_unit_id ON public.stock_movements USING btree (organization_id, item_unit_id) WHERE (item_unit_id IS NOT NULL);


--
-- Name: index_stock_transactions_idempotency; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_transactions_idempotency ON public.stock_transactions USING btree (organization_id, idempotency_key);


--
-- Name: index_stock_transactions_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_transactions_on_organization_id_and_id ON public.stock_transactions USING btree (organization_id, id);


--
-- Name: index_stock_transactions_on_organization_id_and_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_transactions_on_organization_id_and_job_id ON public.stock_transactions USING btree (organization_id, job_id) WHERE (job_id IS NOT NULL);


--
-- Name: index_stock_transactions_on_organization_id_and_occurred_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_transactions_on_organization_id_and_occurred_at ON public.stock_transactions USING btree (organization_id, occurred_at);


--
-- Name: index_stock_transactions_on_organization_id_and_reversal_of_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_stock_transactions_on_organization_id_and_reversal_of_id ON public.stock_transactions USING btree (organization_id, reversal_of_id) WHERE (reversal_of_id IS NOT NULL);


--
-- Name: index_stock_transactions_on_source; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_transactions_on_source ON public.stock_transactions USING btree (organization_id, source_type, source_id);


--
-- Name: index_support_grants_on_granted_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_support_grants_on_granted_by_id ON public.support_grants USING btree (granted_by_id);


--
-- Name: index_support_grants_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_support_grants_on_organization_id_and_id ON public.support_grants USING btree (organization_id, id);


--
-- Name: index_support_grants_on_revoked_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_support_grants_on_revoked_by_id ON public.support_grants USING btree (revoked_by_id);


--
-- Name: index_support_grants_open; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_support_grants_open ON public.support_grants USING btree (organization_id, expires_at) WHERE (revoked_at IS NULL);


--
-- Name: index_support_sessions_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_support_sessions_on_organization_id_and_id ON public.support_sessions USING btree (organization_id, id);


--
-- Name: index_support_sessions_on_organization_id_and_support_grant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_support_sessions_on_organization_id_and_support_grant_id ON public.support_sessions USING btree (organization_id, support_grant_id);


--
-- Name: index_support_sessions_on_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_support_sessions_on_user_id ON public.support_sessions USING btree (user_id);


--
-- Name: index_support_sessions_open; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_support_sessions_open ON public.support_sessions USING btree (user_id, organization_id) WHERE (ended_at IS NULL);


--
-- Name: index_sync_tombstones_on_organization_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sync_tombstones_on_organization_id_and_created_at ON public.sync_tombstones USING btree (organization_id, created_at);


--
-- Name: index_tags_on_org_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tags_on_org_lower_name ON public.tags USING btree (organization_id, lower((name)::text));


--
-- Name: index_tags_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tags_on_organization_id_and_id ON public.tags USING btree (organization_id, id);


--
-- Name: index_units_on_org_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_units_on_org_lower_name ON public.units USING btree (organization_id, lower((name)::text));


--
-- Name: index_units_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_units_on_organization_id_and_id ON public.units USING btree (organization_id, id);


--
-- Name: index_unknown_scans_idempotency; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_unknown_scans_idempotency ON public.stock_count_unknown_scans USING btree (organization_id, client_uuid);


--
-- Name: index_user_sessions_on_token_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_user_sessions_on_token_digest ON public.user_sessions USING btree (token_digest);


--
-- Name: index_user_sessions_on_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_user_sessions_on_user_id ON public.user_sessions USING btree (user_id);


--
-- Name: index_users_on_confirmation_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_confirmation_token ON public.users USING btree (confirmation_token);


--
-- Name: index_users_on_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_email ON public.users USING btree (email);


--
-- Name: index_users_on_last_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_users_on_last_organization_id ON public.users USING btree (last_organization_id);


--
-- Name: index_users_on_reset_password_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_reset_password_token ON public.users USING btree (reset_password_token);


--
-- Name: index_users_on_unlock_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_unlock_token ON public.users USING btree (unlock_token);


--
-- Name: index_vendors_on_org_lower_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_vendors_on_org_lower_name ON public.vendors USING btree (organization_id, lower((name)::text));


--
-- Name: index_vendors_on_organization_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_vendors_on_organization_id_and_id ON public.vendors USING btree (organization_id, id);


--
-- Name: index_webhook_deliveries_on_organization_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_webhook_deliveries_on_organization_id_and_created_at ON public.webhook_deliveries USING btree (organization_id, created_at);


--
-- Name: index_webhook_deliveries_on_webhook_endpoint_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_webhook_deliveries_on_webhook_endpoint_id ON public.webhook_deliveries USING btree (webhook_endpoint_id);


--
-- Name: index_webhook_endpoints_on_organization_id_and_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_webhook_endpoints_on_organization_id_and_active ON public.webhook_endpoints USING btree (organization_id, active);


--
-- Name: audit_events audit_events_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_events_append_only BEFORE DELETE OR UPDATE ON public.audit_events FOR EACH ROW EXECUTE FUNCTION public.magpie_reject_ledger_mutation();


--
-- Name: stock_count_entries stock_count_entries_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER stock_count_entries_append_only BEFORE DELETE OR UPDATE ON public.stock_count_entries FOR EACH ROW EXECUTE FUNCTION public.magpie_reject_ledger_mutation();


--
-- Name: stock_movements stock_movements_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER stock_movements_append_only BEFORE DELETE OR UPDATE ON public.stock_movements FOR EACH ROW EXECUTE FUNCTION public.magpie_reject_ledger_mutation();


--
-- Name: stock_transactions stock_transactions_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER stock_transactions_append_only BEFORE DELETE OR UPDATE ON public.stock_transactions FOR EACH ROW EXECUTE FUNCTION public.magpie_reject_ledger_mutation();


--
-- Name: adjustment_requests fk_adjustment_requests_job; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests
    ADD CONSTRAINT fk_adjustment_requests_job FOREIGN KEY (organization_id, job_id) REFERENCES public.jobs(organization_id, id) ON DELETE SET NULL (job_id);


--
-- Name: reservations fk_rails_01b8a05c28; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservations
    ADD CONSTRAINT fk_rails_01b8a05c28 FOREIGN KEY (organization_id, job_id) REFERENCES public.jobs(organization_id, id);


--
-- Name: stock_count_entries fk_rails_02488cae41; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_entries
    ADD CONSTRAINT fk_rails_02488cae41 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: jobs fk_rails_031314d744; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.jobs
    ADD CONSTRAINT fk_rails_031314d744 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: comments fk_rails_03de2dc08c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comments
    ADD CONSTRAINT fk_rails_03de2dc08c FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: pick_list_lines fk_rails_05a9dc9ce8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_lines
    ADD CONSTRAINT fk_rails_05a9dc9ce8 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: adjustment_requests fk_rails_0680d7eb49; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests
    ADD CONSTRAINT fk_rails_0680d7eb49 FOREIGN KEY (decided_by_id) REFERENCES public.users(id);


--
-- Name: receipts fk_rails_072b54d7f0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipts
    ADD CONSTRAINT fk_rails_072b54d7f0 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: stock_movements fk_rails_081f669265; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT fk_rails_081f669265 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: items fk_rails_082959913a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT fk_rails_082959913a FOREIGN KEY (organization_id, item_group_id) REFERENCES public.item_groups(organization_id, id);


--
-- Name: stock_count_entries fk_rails_08a35186b6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_entries
    ADD CONSTRAINT fk_rails_08a35186b6 FOREIGN KEY (organization_id, stock_count_line_id) REFERENCES public.stock_count_lines(organization_id, id) ON DELETE CASCADE;


--
-- Name: sync_tombstones fk_rails_09e031b282; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sync_tombstones
    ADD CONSTRAINT fk_rails_09e031b282 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: pick_lists fk_rails_0a03524d2d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_lists
    ADD CONSTRAINT fk_rails_0a03524d2d FOREIGN KEY (organization_id, completion_transaction_id) REFERENCES public.stock_transactions(organization_id, id);


--
-- Name: checkouts fk_rails_0a9a55864a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT fk_rails_0a9a55864a FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: reservations fk_rails_0e3e464702; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservations
    ADD CONSTRAINT fk_rails_0e3e464702 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: import_rows fk_rails_0ef993a23a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.import_rows
    ADD CONSTRAINT fk_rails_0ef993a23a FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: invitations fk_rails_0fe4c14f0e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invitations
    ADD CONSTRAINT fk_rails_0fe4c14f0e FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_count_lines fk_rails_108fd97ff5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_lines
    ADD CONSTRAINT fk_rails_108fd97ff5 FOREIGN KEY (last_counted_by_id) REFERENCES public.users(id);


--
-- Name: locations fk_rails_11706deddb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.locations
    ADD CONSTRAINT fk_rails_11706deddb FOREIGN KEY (organization_id, parent_id) REFERENCES public.locations(organization_id, id);


--
-- Name: pick_lists fk_rails_121872ed42; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_lists
    ADD CONSTRAINT fk_rails_121872ed42 FOREIGN KEY (organization_id, destination_location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: import_rows fk_rails_13e503c4a1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.import_rows
    ADD CONSTRAINT fk_rails_13e503c4a1 FOREIGN KEY (import_id) REFERENCES public.imports(id) ON DELETE CASCADE;


--
-- Name: support_sessions fk_rails_14cd9ea1fd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_sessions
    ADD CONSTRAINT fk_rails_14cd9ea1fd FOREIGN KEY (organization_id, support_grant_id) REFERENCES public.support_grants(organization_id, id);


--
-- Name: pick_lists fk_rails_15284c7ff6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_lists
    ADD CONSTRAINT fk_rails_15284c7ff6 FOREIGN KEY (assigned_to_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: count_templates fk_rails_19341badf2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.count_templates
    ADD CONSTRAINT fk_rails_19341badf2 FOREIGN KEY (created_by_id) REFERENCES public.users(id);


--
-- Name: stock_levels fk_rails_199befb68f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_levels
    ADD CONSTRAINT fk_rails_199befb68f FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: support_grants fk_rails_1a16c8875e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_grants
    ADD CONSTRAINT fk_rails_1a16c8875e FOREIGN KEY (granted_by_id) REFERENCES public.users(id);


--
-- Name: stock_transactions fk_rails_1bc518166a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_transactions
    ADD CONSTRAINT fk_rails_1bc518166a FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: purchase_orders fk_rails_1bd94c2c6e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT fk_rails_1bd94c2c6e FOREIGN KEY (organization_id, vendor_id) REFERENCES public.vendors(organization_id, id);


--
-- Name: reservations fk_rails_1c4382c7b7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservations
    ADD CONSTRAINT fk_rails_1c4382c7b7 FOREIGN KEY (organization_id, pick_list_id) REFERENCES public.pick_lists(organization_id, id) ON DELETE CASCADE;


--
-- Name: stock_count_unknown_scans fk_rails_1c8218ba57; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_unknown_scans
    ADD CONSTRAINT fk_rails_1c8218ba57 FOREIGN KEY (resolved_by_id) REFERENCES public.users(id);


--
-- Name: stock_count_entries fk_rails_1de6fdacf3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_entries
    ADD CONSTRAINT fk_rails_1de6fdacf3 FOREIGN KEY (organization_id, stock_count_id) REFERENCES public.stock_counts(organization_id, id) ON DELETE CASCADE;


--
-- Name: support_grants fk_rails_1f0b1aa4fc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_grants
    ADD CONSTRAINT fk_rails_1f0b1aa4fc FOREIGN KEY (revoked_by_id) REFERENCES public.users(id);


--
-- Name: stock_count_entries fk_rails_1fa86b61ee; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_entries
    ADD CONSTRAINT fk_rails_1fa86b61ee FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: memberships fk_rails_1fc89d70eb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_1fc89d70eb FOREIGN KEY (organization_id, role_id) REFERENCES public.roles(organization_id, id);


--
-- Name: receipt_lines fk_rails_200046c7a2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipt_lines
    ADD CONSTRAINT fk_rails_200046c7a2 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: item_barcodes fk_rails_20244f3a2b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_barcodes
    ADD CONSTRAINT fk_rails_20244f3a2b FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: webhook_endpoints fk_rails_212be07d28; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_endpoints
    ADD CONSTRAINT fk_rails_212be07d28 FOREIGN KEY (created_by_id) REFERENCES public.users(id);


--
-- Name: webhook_endpoints fk_rails_21808fa528; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_endpoints
    ADD CONSTRAINT fk_rails_21808fa528 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: pick_list_lines fk_rails_2330f284c6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_lines
    ADD CONSTRAINT fk_rails_2330f284c6 FOREIGN KEY (organization_id, lot_id) REFERENCES public.lots(organization_id, id);


--
-- Name: pick_list_lines fk_rails_267c09f11f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_lines
    ADD CONSTRAINT fk_rails_267c09f11f FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: exports fk_rails_26b155474a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exports
    ADD CONSTRAINT fk_rails_26b155474a FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: adjustment_requests fk_rails_2802a053e6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests
    ADD CONSTRAINT fk_rails_2802a053e6 FOREIGN KEY (requested_by_id) REFERENCES public.users(id);


--
-- Name: adjustment_requests fk_rails_2842c467c3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests
    ADD CONSTRAINT fk_rails_2842c467c3 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: custom_field_definitions fk_rails_29d089548f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.custom_field_definitions
    ADD CONSTRAINT fk_rails_29d089548f FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_counts fk_rails_2a27e55c2d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_counts
    ADD CONSTRAINT fk_rails_2a27e55c2d FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: items fk_rails_2a3bf09b24; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT fk_rails_2a3bf09b24 FOREIGN KEY (organization_id, category_id) REFERENCES public.categories(organization_id, id);


--
-- Name: reorder_levels fk_rails_2d4849f8cc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_levels
    ADD CONSTRAINT fk_rails_2d4849f8cc FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: reorder_levels fk_rails_2e0d78ef2d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_levels
    ADD CONSTRAINT fk_rails_2e0d78ef2d FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: roles fk_rails_2f99738edd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT fk_rails_2f99738edd FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: recent_views fk_rails_30e3d00c41; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recent_views
    ADD CONSTRAINT fk_rails_30e3d00c41 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id) ON DELETE CASCADE;


--
-- Name: stock_levels fk_rails_37a69d985f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_levels
    ADD CONSTRAINT fk_rails_37a69d985f FOREIGN KEY (organization_id, lot_id) REFERENCES public.lots(organization_id, id);


--
-- Name: item_groups fk_rails_38da7e4595; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_groups
    ADD CONSTRAINT fk_rails_38da7e4595 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: webhook_deliveries fk_rails_392378d371; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_deliveries
    ADD CONSTRAINT fk_rails_392378d371 FOREIGN KEY (webhook_endpoint_id) REFERENCES public.webhook_endpoints(id) ON DELETE CASCADE;


--
-- Name: stock_count_assignments fk_rails_392a0103c8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_assignments
    ADD CONSTRAINT fk_rails_392a0103c8 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: notifications fk_rails_394d9847aa; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT fk_rails_394d9847aa FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: purchase_orders fk_rails_3c1ce09582; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT fk_rails_3c1ce09582 FOREIGN KEY (approved_by_id) REFERENCES public.users(id);


--
-- Name: invitations fk_rails_3d8c31759f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invitations
    ADD CONSTRAINT fk_rails_3d8c31759f FOREIGN KEY (accepted_by_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: memberships fk_rails_42a6d48371; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_42a6d48371 FOREIGN KEY (invited_by_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: push_devices fk_rails_4389e5ccb6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.push_devices
    ADD CONSTRAINT fk_rails_4389e5ccb6 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: checkout_returns fk_rails_4808930503; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkout_returns
    ADD CONSTRAINT fk_rails_4808930503 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: adjustment_requests fk_rails_48a6308a0c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests
    ADD CONSTRAINT fk_rails_48a6308a0c FOREIGN KEY (organization_id, lot_id) REFERENCES public.lots(organization_id, id);


--
-- Name: checkout_returns fk_rails_4b60cf22bd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkout_returns
    ADD CONSTRAINT fk_rails_4b60cf22bd FOREIGN KEY (organization_id, checkout_id) REFERENCES public.checkouts(organization_id, id) ON DELETE CASCADE;


--
-- Name: checkouts fk_rails_4d22bc0746; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT fk_rails_4d22bc0746 FOREIGN KEY (lot_id) REFERENCES public.lots(id);


--
-- Name: offline_mutations fk_rails_4d47acec01; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offline_mutations
    ADD CONSTRAINT fk_rails_4d47acec01 FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: item_tags fk_rails_51f58fc3f2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_tags
    ADD CONSTRAINT fk_rails_51f58fc3f2 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: items fk_rails_54526e9fab; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT fk_rails_54526e9fab FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: purchase_orders fk_rails_547db38849; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT fk_rails_547db38849 FOREIGN KEY (submitted_by_id) REFERENCES public.users(id);


--
-- Name: stock_count_unknown_scans fk_rails_55aa372788; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_unknown_scans
    ADD CONSTRAINT fk_rails_55aa372788 FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: receipts fk_rails_55aed94215; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipts
    ADD CONSTRAINT fk_rails_55aed94215 FOREIGN KEY (received_by_id) REFERENCES public.users(id);


--
-- Name: stock_count_unknown_scans fk_rails_55e876c183; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_unknown_scans
    ADD CONSTRAINT fk_rails_55e876c183 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: stock_count_lines fk_rails_5adc34f51a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_lines
    ADD CONSTRAINT fk_rails_5adc34f51a FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_movements fk_rails_5adf3ee07c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT fk_rails_5adf3ee07c FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: stock_movements fk_rails_5c15509195; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT fk_rails_5c15509195 FOREIGN KEY (organization_id, lot_id) REFERENCES public.lots(organization_id, id);


--
-- Name: reorder_levels fk_rails_5c60bed427; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_levels
    ADD CONSTRAINT fk_rails_5c60bed427 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: kit_lines fk_rails_5d1852f20f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kit_lines
    ADD CONSTRAINT fk_rails_5d1852f20f FOREIGN KEY (organization_id, kit_id) REFERENCES public.kits(organization_id, id) ON DELETE CASCADE;


--
-- Name: stock_movements fk_rails_607dc97c0b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT fk_rails_607dc97c0b FOREIGN KEY (organization_id, item_unit_id) REFERENCES public.item_units(organization_id, id);


--
-- Name: adjustment_requests fk_rails_623f5df916; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests
    ADD CONSTRAINT fk_rails_623f5df916 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_movements fk_rails_634fa38ab0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT fk_rails_634fa38ab0 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: stock_count_lines fk_rails_638aa8510c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_lines
    ADD CONSTRAINT fk_rails_638aa8510c FOREIGN KEY (resolved_by_id) REFERENCES public.users(id);


--
-- Name: memberships fk_rails_64267aab58; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_64267aab58 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: sales_imports fk_rails_648a2f665a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_imports
    ADD CONSTRAINT fk_rails_648a2f665a FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: folders fk_rails_67521b0ffb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.folders
    ADD CONSTRAINT fk_rails_67521b0ffb FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: purchase_order_lines fk_rails_67821b4ce6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_order_lines
    ADD CONSTRAINT fk_rails_67821b4ce6 FOREIGN KEY (organization_id, purchase_order_id) REFERENCES public.purchase_orders(organization_id, id) ON DELETE CASCADE;


--
-- Name: jobs fk_rails_6861f589d1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.jobs
    ADD CONSTRAINT fk_rails_6861f589d1 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: sales_imports fk_rails_6d3d49cdea; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_imports
    ADD CONSTRAINT fk_rails_6d3d49cdea FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: favorites fk_rails_6dc8429808; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.favorites
    ADD CONSTRAINT fk_rails_6dc8429808 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id) ON DELETE CASCADE;


--
-- Name: offline_mutations fk_rails_6dc9b71e04; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offline_mutations
    ADD CONSTRAINT fk_rails_6dc9b71e04 FOREIGN KEY (api_token_id) REFERENCES public.api_tokens(id) ON DELETE SET NULL;


--
-- Name: api_tokens fk_rails_701d89e8df; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_tokens
    ADD CONSTRAINT fk_rails_701d89e8df FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: item_packs fk_rails_706d63e806; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_packs
    ADD CONSTRAINT fk_rails_706d63e806 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_count_lines fk_rails_712b9cf45c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_lines
    ADD CONSTRAINT fk_rails_712b9cf45c FOREIGN KEY (organization_id, stock_count_id) REFERENCES public.stock_counts(organization_id, id) ON DELETE CASCADE;


--
-- Name: purchase_orders fk_rails_7139e543c2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT fk_rails_7139e543c2 FOREIGN KEY (created_by_id) REFERENCES public.users(id);


--
-- Name: kit_lines fk_rails_7426ea2090; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kit_lines
    ADD CONSTRAINT fk_rails_7426ea2090 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: push_devices fk_rails_7529d80930; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.push_devices
    ADD CONSTRAINT fk_rails_7529d80930 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: purchase_orders fk_rails_76080e3d94; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT fk_rails_76080e3d94 FOREIGN KEY (organization_id, stock_count_id) REFERENCES public.stock_counts(organization_id, id);


--
-- Name: saved_reports fk_rails_779381f8b9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.saved_reports
    ADD CONSTRAINT fk_rails_779381f8b9 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: purchase_order_lines fk_rails_7c825b25e2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_order_lines
    ADD CONSTRAINT fk_rails_7c825b25e2 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: pick_list_lines fk_rails_7ca22d19ce; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_lines
    ADD CONSTRAINT fk_rails_7ca22d19ce FOREIGN KEY (organization_id, pick_list_id) REFERENCES public.pick_lists(organization_id, id) ON DELETE CASCADE;


--
-- Name: membership_locations fk_rails_7ca7f07c94; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_locations
    ADD CONSTRAINT fk_rails_7ca7f07c94 FOREIGN KEY (organization_id, membership_id) REFERENCES public.memberships(organization_id, id) ON DELETE CASCADE;


--
-- Name: pick_lists fk_rails_7ddeaf7d70; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_lists
    ADD CONSTRAINT fk_rails_7ddeaf7d70 FOREIGN KEY (created_by_id) REFERENCES public.users(id);


--
-- Name: checkout_returns fk_rails_804edbe162; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkout_returns
    ADD CONSTRAINT fk_rails_804edbe162 FOREIGN KEY (returned_by_id) REFERENCES public.users(id);


--
-- Name: receipt_lines fk_rails_80c2913a03; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipt_lines
    ADD CONSTRAINT fk_rails_80c2913a03 FOREIGN KEY (organization_id, lot_id) REFERENCES public.lots(organization_id, id);


--
-- Name: exports fk_rails_80e54ec728; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exports
    ADD CONSTRAINT fk_rails_80e54ec728 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: reservations fk_rails_81a51e3722; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservations
    ADD CONSTRAINT fk_rails_81a51e3722 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: checkouts fk_rails_822c71294a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT fk_rails_822c71294a FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: item_barcodes fk_rails_8300f4ee84; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_barcodes
    ADD CONSTRAINT fk_rails_8300f4ee84 FOREIGN KEY (organization_id, item_pack_id) REFERENCES public.item_packs(organization_id, id);


--
-- Name: locations fk_rails_84778edc55; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.locations
    ADD CONSTRAINT fk_rails_84778edc55 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: reservations fk_rails_85d57d72c4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservations
    ADD CONSTRAINT fk_rails_85d57d72c4 FOREIGN KEY (created_by_id) REFERENCES public.users(id);


--
-- Name: items fk_rails_86c1b16e97; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT fk_rails_86c1b16e97 FOREIGN KEY (created_by_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: stock_count_assignments fk_rails_882fdaac2d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_assignments
    ADD CONSTRAINT fk_rails_882fdaac2d FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: receipts fk_rails_886529c2f0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipts
    ADD CONSTRAINT fk_rails_886529c2f0 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: purchase_order_lines fk_rails_8a69a1be05; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_order_lines
    ADD CONSTRAINT fk_rails_8a69a1be05 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: alerts fk_rails_8c36adee1e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.alerts
    ADD CONSTRAINT fk_rails_8c36adee1e FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: favorites fk_rails_8efaeae32b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.favorites
    ADD CONSTRAINT fk_rails_8efaeae32b FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: categories fk_rails_8fa20c9b22; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT fk_rails_8fa20c9b22 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: invitations fk_rails_900e3f343c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invitations
    ADD CONSTRAINT fk_rails_900e3f343c FOREIGN KEY (organization_id, role_id) REFERENCES public.roles(organization_id, id);


--
-- Name: stock_movements fk_rails_904ad89629; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_movements
    ADD CONSTRAINT fk_rails_904ad89629 FOREIGN KEY (organization_id, stock_transaction_id) REFERENCES public.stock_transactions(organization_id, id);


--
-- Name: kit_lines fk_rails_907ca974c9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kit_lines
    ADD CONSTRAINT fk_rails_907ca974c9 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: items fk_rails_90a4b40542; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT fk_rails_90a4b40542 FOREIGN KEY (organization_id, folder_id) REFERENCES public.folders(organization_id, id);


--
-- Name: support_sessions fk_rails_91be47edc6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_sessions
    ADD CONSTRAINT fk_rails_91be47edc6 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_count_lines fk_rails_9439952d48; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_lines
    ADD CONSTRAINT fk_rails_9439952d48 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: stock_count_unknown_scans fk_rails_96481130db; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_unknown_scans
    ADD CONSTRAINT fk_rails_96481130db FOREIGN KEY (organization_id, stock_count_id) REFERENCES public.stock_counts(organization_id, id) ON DELETE CASCADE;


--
-- Name: adjustment_requests fk_rails_9837a3fe82; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests
    ADD CONSTRAINT fk_rails_9837a3fe82 FOREIGN KEY (organization_id, stock_transaction_id) REFERENCES public.stock_transactions(organization_id, id);


--
-- Name: vendors fk_rails_9879ed9530; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vendors
    ADD CONSTRAINT fk_rails_9879ed9530 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: memberships fk_rails_99326fb65d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_99326fb65d FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: active_storage_variant_records fk_rails_993965df05; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records
    ADD CONSTRAINT fk_rails_993965df05 FOREIGN KEY (blob_id) REFERENCES public.active_storage_blobs(id);


--
-- Name: stock_transactions fk_rails_9cafc9c262; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_transactions
    ADD CONSTRAINT fk_rails_9cafc9c262 FOREIGN KEY (organization_id, job_id) REFERENCES public.jobs(organization_id, id);


--
-- Name: kits fk_rails_9d752591c0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kits
    ADD CONSTRAINT fk_rails_9d752591c0 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: saved_reports fk_rails_9f4ebdc617; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.saved_reports
    ADD CONSTRAINT fk_rails_9f4ebdc617 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: user_sessions fk_rails_9fa262d742; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sessions
    ADD CONSTRAINT fk_rails_9fa262d742 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: adjustment_requests fk_rails_9fb7e9dab1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adjustment_requests
    ADD CONSTRAINT fk_rails_9fb7e9dab1 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: recent_views fk_rails_9ff24ef90b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recent_views
    ADD CONSTRAINT fk_rails_9ff24ef90b FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_counts fk_rails_a2f0ca5185; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_counts
    ADD CONSTRAINT fk_rails_a2f0ca5185 FOREIGN KEY (created_by_id) REFERENCES public.users(id);


--
-- Name: pick_list_line_units fk_rails_a45d1ea6d3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_line_units
    ADD CONSTRAINT fk_rails_a45d1ea6d3 FOREIGN KEY (organization_id, pick_list_line_id) REFERENCES public.pick_list_lines(organization_id, id) ON DELETE CASCADE;


--
-- Name: organizations fk_rails_a73d32c37b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT fk_rails_a73d32c37b FOREIGN KEY (deletion_requested_by_id) REFERENCES public.users(id);


--
-- Name: purchase_orders fk_rails_a7a90efe9f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT fk_rails_a7a90efe9f FOREIGN KEY (organization_id, ship_to_location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: count_templates fk_rails_a8a050ce27; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.count_templates
    ADD CONSTRAINT fk_rails_a8a050ce27 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: alerts fk_rails_ad348a38bd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.alerts
    ADD CONSTRAINT fk_rails_ad348a38bd FOREIGN KEY (dismissed_by_id) REFERENCES public.users(id);


--
-- Name: purchase_orders fk_rails_afaf53d2a6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT fk_rails_afaf53d2a6 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: membership_locations fk_rails_b04af13061; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_locations
    ADD CONSTRAINT fk_rails_b04af13061 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id) ON DELETE CASCADE;


--
-- Name: notifications fk_rails_b080fb4855; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT fk_rails_b080fb4855 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: imports fk_rails_b1e2154c26; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.imports
    ADD CONSTRAINT fk_rails_b1e2154c26 FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: items fk_rails_b1ffe60699; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT fk_rails_b1ffe60699 FOREIGN KEY (organization_id, vendor_id) REFERENCES public.vendors(organization_id, id);


--
-- Name: support_grants fk_rails_b292a02870; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_grants
    ADD CONSTRAINT fk_rails_b292a02870 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: notifications fk_rails_b2e1cbea35; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT fk_rails_b2e1cbea35 FOREIGN KEY (alert_id) REFERENCES public.alerts(id) ON DELETE SET NULL;


--
-- Name: offline_mutations fk_rails_b323a0cff7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offline_mutations
    ADD CONSTRAINT fk_rails_b323a0cff7 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: people fk_rails_b39dcee1e8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.people
    ADD CONSTRAINT fk_rails_b39dcee1e8 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: item_tags fk_rails_b3d452df64; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_tags
    ADD CONSTRAINT fk_rails_b3d452df64 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id) ON DELETE CASCADE;


--
-- Name: comments fk_rails_b5b64d6bc9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comments
    ADD CONSTRAINT fk_rails_b5b64d6bc9 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: folders fk_rails_b781a930ef; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.folders
    ADD CONSTRAINT fk_rails_b781a930ef FOREIGN KEY (organization_id, parent_id) REFERENCES public.folders(organization_id, id);


--
-- Name: checkouts fk_rails_b8e7602101; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT fk_rails_b8e7602101 FOREIGN KEY (organization_id, person_id) REFERENCES public.people(organization_id, id);


--
-- Name: checkouts fk_rails_b9d8b36046; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT fk_rails_b9d8b36046 FOREIGN KEY (organization_id, item_unit_id) REFERENCES public.item_units(organization_id, id);


--
-- Name: sales_imports fk_rails_ba7ed2cf1b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_imports
    ADD CONSTRAINT fk_rails_ba7ed2cf1b FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: solid_errors_occurrences fk_rails_bab819a82b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_errors_occurrences
    ADD CONSTRAINT fk_rails_bab819a82b FOREIGN KEY (error_id) REFERENCES public.solid_errors(id);


--
-- Name: users fk_rails_bb5362b0e2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT fk_rails_bb5362b0e2 FOREIGN KEY (last_organization_id) REFERENCES public.organizations(id) ON DELETE SET NULL;


--
-- Name: stock_transactions fk_rails_bb96296273; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_transactions
    ADD CONSTRAINT fk_rails_bb96296273 FOREIGN KEY (organization_id, reversal_of_id) REFERENCES public.stock_transactions(organization_id, id);


--
-- Name: audit_events fk_rails_be0ed9e37f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events
    ADD CONSTRAINT fk_rails_be0ed9e37f FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: item_units fk_rails_be929a8566; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_units
    ADD CONSTRAINT fk_rails_be929a8566 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: reservations fk_rails_bf8a5a02cd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservations
    ADD CONSTRAINT fk_rails_bf8a5a02cd FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: lots fk_rails_bff3067656; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lots
    ADD CONSTRAINT fk_rails_bff3067656 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: pick_list_line_units fk_rails_c1a3c0e9c2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_line_units
    ADD CONSTRAINT fk_rails_c1a3c0e9c2 FOREIGN KEY (organization_id, item_unit_id) REFERENCES public.item_units(organization_id, id);


--
-- Name: checkouts fk_rails_c220309b29; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT fk_rails_c220309b29 FOREIGN KEY (checked_out_by_id) REFERENCES public.users(id);


--
-- Name: active_storage_attachments fk_rails_c3b3935057; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT fk_rails_c3b3935057 FOREIGN KEY (blob_id) REFERENCES public.active_storage_blobs(id);


--
-- Name: pick_lists fk_rails_c461c3fcfe; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_lists
    ADD CONSTRAINT fk_rails_c461c3fcfe FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: jobs fk_rails_c4f56411f8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.jobs
    ADD CONSTRAINT fk_rails_c4f56411f8 FOREIGN KEY (created_by_id) REFERENCES public.users(id);


--
-- Name: receipts fk_rails_c57cac540e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipts
    ADD CONSTRAINT fk_rails_c57cac540e FOREIGN KEY (organization_id, purchase_order_id) REFERENCES public.purchase_orders(organization_id, id);


--
-- Name: stock_counts fk_rails_c7fd71c3e5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_counts
    ADD CONSTRAINT fk_rails_c7fd71c3e5 FOREIGN KEY (completed_by_id) REFERENCES public.users(id);


--
-- Name: stock_levels fk_rails_c8229047b8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_levels
    ADD CONSTRAINT fk_rails_c8229047b8 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: checkout_returns fk_rails_cae5c8294a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkout_returns
    ADD CONSTRAINT fk_rails_cae5c8294a FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: people fk_rails_cc3c1c1fca; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.people
    ADD CONSTRAINT fk_rails_cc3c1c1fca FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: checkout_returns fk_rails_cd5354cdf7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkout_returns
    ADD CONSTRAINT fk_rails_cd5354cdf7 FOREIGN KEY (organization_id, stock_transaction_id) REFERENCES public.stock_transactions(organization_id, id);


--
-- Name: stock_count_entries fk_rails_cdb2be630b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_entries
    ADD CONSTRAINT fk_rails_cdb2be630b FOREIGN KEY (organization_id, item_unit_id) REFERENCES public.item_units(organization_id, id);


--
-- Name: stock_count_lines fk_rails_d1172fe0a4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_lines
    ADD CONSTRAINT fk_rails_d1172fe0a4 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: favorites fk_rails_d15744e438; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.favorites
    ADD CONSTRAINT fk_rails_d15744e438 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: pick_lists fk_rails_d213ee4db4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_lists
    ADD CONSTRAINT fk_rails_d213ee4db4 FOREIGN KEY (organization_id, job_id) REFERENCES public.jobs(organization_id, id);


--
-- Name: audit_events fk_rails_d27dff91d1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events
    ADD CONSTRAINT fk_rails_d27dff91d1 FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: checkouts fk_rails_d364b7b525; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT fk_rails_d364b7b525 FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: number_sequences fk_rails_d44d0d9376; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.number_sequences
    ADD CONSTRAINT fk_rails_d44d0d9376 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_transactions fk_rails_d4eb1a2713; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_transactions
    ADD CONSTRAINT fk_rails_d4eb1a2713 FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: imports fk_rails_d57890ddd8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.imports
    ADD CONSTRAINT fk_rails_d57890ddd8 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: invitations fk_rails_d799c974a1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invitations
    ADD CONSTRAINT fk_rails_d799c974a1 FOREIGN KEY (invited_by_id) REFERENCES public.users(id);


--
-- Name: stock_count_assignments fk_rails_d9b1952288; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_assignments
    ADD CONSTRAINT fk_rails_d9b1952288 FOREIGN KEY (organization_id, stock_count_id) REFERENCES public.stock_counts(organization_id, id) ON DELETE CASCADE;


--
-- Name: item_packs fk_rails_dc6d91b7bd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_packs
    ADD CONSTRAINT fk_rails_dc6d91b7bd FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: receipts fk_rails_dc81a9bd5e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipts
    ADD CONSTRAINT fk_rails_dc81a9bd5e FOREIGN KEY (organization_id, stock_transaction_id) REFERENCES public.stock_transactions(organization_id, id);


--
-- Name: membership_locations fk_rails_df267dfc99; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_locations
    ADD CONSTRAINT fk_rails_df267dfc99 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_count_lines fk_rails_df39262ea7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_lines
    ADD CONSTRAINT fk_rails_df39262ea7 FOREIGN KEY (organization_id, lot_id) REFERENCES public.lots(organization_id, id);


--
-- Name: pick_list_line_units fk_rails_e1822d18c3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_line_units
    ADD CONSTRAINT fk_rails_e1822d18c3 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_levels fk_rails_e282ecc8ca; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_levels
    ADD CONSTRAINT fk_rails_e282ecc8ca FOREIGN KEY (organization_id, location_id) REFERENCES public.locations(organization_id, id);


--
-- Name: stock_count_assignments fk_rails_e2a87b1f79; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_assignments
    ADD CONSTRAINT fk_rails_e2a87b1f79 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_counts fk_rails_e3dfc84d2b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_counts
    ADD CONSTRAINT fk_rails_e3dfc84d2b FOREIGN KEY (organization_id, recount_of_id) REFERENCES public.stock_counts(organization_id, id);


--
-- Name: units fk_rails_e908043799; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.units
    ADD CONSTRAINT fk_rails_e908043799 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: pick_list_lines fk_rails_e93e4525d3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pick_list_lines
    ADD CONSTRAINT fk_rails_e93e4525d3 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: webhook_deliveries fk_rails_ea5a0897ac; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_deliveries
    ADD CONSTRAINT fk_rails_ea5a0897ac FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: checkouts fk_rails_ea8d1d4c3a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT fk_rails_ea8d1d4c3a FOREIGN KEY (organization_id, job_id) REFERENCES public.jobs(organization_id, id);


--
-- Name: tags fk_rails_eaf6ac9c85; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tags
    ADD CONSTRAINT fk_rails_eaf6ac9c85 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: item_units fk_rails_ebe688edb4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_units
    ADD CONSTRAINT fk_rails_ebe688edb4 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: lots fk_rails_ecc1ad11c6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lots
    ADD CONSTRAINT fk_rails_ecc1ad11c6 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: receipt_lines fk_rails_ed0ede0254; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipt_lines
    ADD CONSTRAINT fk_rails_ed0ede0254 FOREIGN KEY (organization_id, receipt_id) REFERENCES public.receipts(organization_id, id) ON DELETE CASCADE;


--
-- Name: stock_count_unknown_scans fk_rails_ef328c51cf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_unknown_scans
    ADD CONSTRAINT fk_rails_ef328c51cf FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: stock_counts fk_rails_f07f320bfc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_counts
    ADD CONSTRAINT fk_rails_f07f320bfc FOREIGN KEY (organization_id, completion_transaction_id) REFERENCES public.stock_transactions(organization_id, id);


--
-- Name: support_sessions fk_rails_f1508cc4ea; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_sessions
    ADD CONSTRAINT fk_rails_f1508cc4ea FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: api_tokens fk_rails_f16b5e0447; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_tokens
    ADD CONSTRAINT fk_rails_f16b5e0447 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: item_units fk_rails_f3e84e9c9b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_units
    ADD CONSTRAINT fk_rails_f3e84e9c9b FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id);


--
-- Name: receipt_lines fk_rails_f4d97110fe; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receipt_lines
    ADD CONSTRAINT fk_rails_f4d97110fe FOREIGN KEY (organization_id, purchase_order_line_id) REFERENCES public.purchase_order_lines(organization_id, id);


--
-- Name: checkouts fk_rails_f673a296a3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.checkouts
    ADD CONSTRAINT fk_rails_f673a296a3 FOREIGN KEY (organization_id, checkout_transaction_id) REFERENCES public.stock_transactions(organization_id, id);


--
-- Name: item_tags fk_rails_f6bc354fe5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_tags
    ADD CONSTRAINT fk_rails_f6bc354fe5 FOREIGN KEY (organization_id, tag_id) REFERENCES public.tags(organization_id, id) ON DELETE CASCADE;


--
-- Name: recent_views fk_rails_f7606a6802; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recent_views
    ADD CONSTRAINT fk_rails_f7606a6802 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: item_barcodes fk_rails_f8205c37a7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_barcodes
    ADD CONSTRAINT fk_rails_f8205c37a7 FOREIGN KEY (organization_id, item_id) REFERENCES public.items(organization_id, id) ON DELETE CASCADE;


--
-- Name: items fk_rails_f974da80d3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT fk_rails_f974da80d3 FOREIGN KEY (organization_id, unit_id) REFERENCES public.units(organization_id, id);


--
-- Name: stock_count_unknown_scans fk_rails_fd3a40e9d2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_count_unknown_scans
    ADD CONSTRAINT fk_rails_fd3a40e9d2 FOREIGN KEY (organization_id, resolved_item_id) REFERENCES public.items(organization_id, id);


--
-- Name: stock_counts fk_stock_counts_count_template; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_counts
    ADD CONSTRAINT fk_stock_counts_count_template FOREIGN KEY (organization_id, count_template_id) REFERENCES public.count_templates(organization_id, id) ON DELETE SET NULL (count_template_id);


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261208161907'),
('20261203234321'),
('20261202191000'),
('20261202190000'),
('20261128000001'),
('20261127231500'),
('20261127230526'),
('20261126000008'),
('20261126000007'),
('20261126000006'),
('20261126000005'),
('20261126000004'),
('20261126000003'),
('20261126000002'),
('20261126000001'),
('20261125000001'),
('20261124000003'),
('20261124000002'),
('20261124000001'),
('20261123000002'),
('20261123000001'),
('20261112000002'),
('20261112000001'),
('20261111150329'),
('20261111000014'),
('20261111000013'),
('20261111000012'),
('20261111000011'),
('20261111000010'),
('20261111000009'),
('20261111000008'),
('20261111000007'),
('20261111000006'),
('20261111000005'),
('20261111000004'),
('20261111000003'),
('20261111000002'),
('20261111000001');

