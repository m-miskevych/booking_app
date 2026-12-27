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


SET default_tablespace = '';

SET default_table_access_method = heap;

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
-- Name: availability_ranges; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.availability_ranges (
    id bigint NOT NULL,
    trainer_id bigint NOT NULL,
    starts_at timestamp(6) without time zone NOT NULL,
    ends_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT availability_ranges_ends_after_starts CHECK ((ends_at > starts_at))
);


--
-- Name: availability_ranges_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.availability_ranges_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: availability_ranges_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.availability_ranges_id_seq OWNED BY public.availability_ranges.id;


--
-- Name: bookings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bookings (
    id bigint NOT NULL,
    trainer_id bigint NOT NULL,
    client_id bigint NOT NULL,
    created_by_id bigint NOT NULL,
    starts_at timestamp(6) without time zone NOT NULL,
    ends_at timestamp(6) without time zone NOT NULL,
    status character varying(20) DEFAULT 'confirmed'::character varying NOT NULL,
    cancelled_at timestamp(6) without time zone,
    cancelled_by_id bigint,
    late_cancellation boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT bookings_cancelled_by_participant CHECK (((cancelled_by_id IS NULL) OR ((cancelled_by_id = trainer_id) OR (cancelled_by_id = client_id)))),
    CONSTRAINT bookings_cancelled_state CHECK ((((status)::text <> 'cancelled'::text) OR ((cancelled_at IS NOT NULL) AND (cancelled_by_id IS NOT NULL)))),
    CONSTRAINT bookings_confirmed_state CHECK ((((status)::text <> 'confirmed'::text) OR ((cancelled_at IS NULL) AND (cancelled_by_id IS NULL) AND (late_cancellation = false)))),
    CONSTRAINT bookings_created_by_participant CHECK (((created_by_id = trainer_id) OR (created_by_id = client_id))),
    CONSTRAINT bookings_late_cancellation_state CHECK (((late_cancellation = false) OR (((status)::text = 'cancelled'::text) AND (cancelled_by_id = client_id)))),
    CONSTRAINT bookings_sixty_minutes CHECK ((ends_at = (starts_at + '01:00:00'::interval))),
    CONSTRAINT bookings_status_check CHECK (((status)::text = ANY ((ARRAY['confirmed'::character varying, 'cancelled'::character varying])::text[]))),
    CONSTRAINT bookings_trainer_not_client CHECK ((trainer_id <> client_id))
);


--
-- Name: bookings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.bookings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: bookings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.bookings_id_seq OWNED BY public.bookings.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    name text NOT NULL,
    email text NOT NULL,
    role character varying(20) NOT NULL,
    trainer_id bigint,
    active boolean DEFAULT true NOT NULL,
    encrypted_password character varying DEFAULT ''::character varying NOT NULL,
    reset_password_token character varying,
    reset_password_sent_at timestamp(6) without time zone,
    invitation_token character varying,
    invitation_created_at timestamp(6) without time zone,
    invitation_sent_at timestamp(6) without time zone,
    invitation_accepted_at timestamp(6) without time zone,
    invitation_limit integer,
    invited_by_type character varying,
    invited_by_id bigint,
    invitations_count integer DEFAULT 0,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT users_email_normalized CHECK (((email = lower(btrim(email))) AND (email <> ''::text))),
    CONSTRAINT users_name_not_blank CHECK ((btrim(name) <> ''::text)),
    CONSTRAINT users_not_own_trainer CHECK ((trainer_id <> id)),
    CONSTRAINT users_role_check CHECK (((role)::text = ANY ((ARRAY['trainer'::character varying, 'client'::character varying])::text[]))),
    CONSTRAINT users_role_trainer_consistency CHECK (((((role)::text = 'trainer'::text) AND (trainer_id IS NULL)) OR (((role)::text = 'client'::text) AND (trainer_id IS NOT NULL))))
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
-- Name: availability_ranges id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.availability_ranges ALTER COLUMN id SET DEFAULT nextval('public.availability_ranges_id_seq'::regclass);


--
-- Name: bookings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings ALTER COLUMN id SET DEFAULT nextval('public.bookings_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: availability_ranges availability_ranges_no_overlap; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.availability_ranges
    ADD CONSTRAINT availability_ranges_no_overlap EXCLUDE USING gist (trainer_id WITH =, tsrange(starts_at, ends_at, '[)'::text) WITH &&);


--
-- Name: availability_ranges availability_ranges_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.availability_ranges
    ADD CONSTRAINT availability_ranges_pkey PRIMARY KEY (id);


--
-- Name: bookings bookings_no_overlap; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_no_overlap EXCLUDE USING gist (trainer_id WITH =, tsrange(starts_at, ends_at, '[)'::text) WITH &&) WHERE (((status)::text = 'confirmed'::text));


--
-- Name: bookings bookings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: index_availability_ranges_on_trainer_id_and_starts_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_availability_ranges_on_trainer_id_and_starts_at ON public.availability_ranges USING btree (trainer_id, starts_at);


--
-- Name: index_bookings_on_cancelled_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_bookings_on_cancelled_by_id ON public.bookings USING btree (cancelled_by_id);


--
-- Name: index_bookings_on_client_id_and_status_and_starts_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_bookings_on_client_id_and_status_and_starts_at ON public.bookings USING btree (client_id, status, starts_at);


--
-- Name: index_bookings_on_created_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_bookings_on_created_by_id ON public.bookings USING btree (created_by_id);


--
-- Name: index_bookings_on_trainer_id_and_starts_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_bookings_on_trainer_id_and_starts_at ON public.bookings USING btree (trainer_id, starts_at);


--
-- Name: index_bookings_on_trainer_id_and_status_and_starts_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_bookings_on_trainer_id_and_status_and_starts_at ON public.bookings USING btree (trainer_id, status, starts_at);


--
-- Name: index_users_on_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_email ON public.users USING btree (email);


--
-- Name: index_users_on_invitation_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_invitation_token ON public.users USING btree (invitation_token) WHERE (invitation_token IS NOT NULL);


--
-- Name: index_users_on_invited_by_type_and_invited_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_users_on_invited_by_type_and_invited_by_id ON public.users USING btree (invited_by_type, invited_by_id);


--
-- Name: index_users_on_reset_password_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_reset_password_token ON public.users USING btree (reset_password_token) WHERE (reset_password_token IS NOT NULL);


--
-- Name: index_users_on_trainer_id_and_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_users_on_trainer_id_and_active ON public.users USING btree (trainer_id, active);


--
-- Name: users fk_rails_07079c2769; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT fk_rails_07079c2769 FOREIGN KEY (trainer_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: bookings fk_rails_27f28f8694; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT fk_rails_27f28f8694 FOREIGN KEY (created_by_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: bookings fk_rails_2c503ea743; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT fk_rails_2c503ea743 FOREIGN KEY (client_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: availability_ranges fk_rails_30f68996dd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.availability_ranges
    ADD CONSTRAINT fk_rails_30f68996dd FOREIGN KEY (trainer_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: bookings fk_rails_7374c2b490; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT fk_rails_7374c2b490 FOREIGN KEY (trainer_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: bookings fk_rails_f538e938f1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT fk_rails_f538e938f1 FOREIGN KEY (cancelled_by_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261227120200'),
('20261227120100'),
('20261227120000'),
('20261224102501');

