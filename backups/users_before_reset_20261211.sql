--
-- PostgreSQL database dump
--

\restrict KjuLzihz84CxBgMISDTouf4ccdWUgC7jqOpp9f0pPLbaXXfA0JbrG6IptVL5KOe

-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.12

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
-- Data for Name: users; Type: TABLE DATA; Schema: auth; Owner: supabase_auth_admin
--

COPY auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, invited_at, confirmation_token, confirmation_sent_at, recovery_token, recovery_sent_at, email_change_token_new, email_change, email_change_sent_at, last_sign_in_at, raw_app_meta_data, raw_user_meta_data, is_super_admin, created_at, updated_at, phone, phone_confirmed_at, phone_change, phone_change_token, phone_change_sent_at, email_change_token_current, email_change_confirm_status, banned_until, reauthentication_token, reauthentication_sent_at, is_sso_user, deleted_at, is_anonymous) FROM stdin;
00000000-0000-0000-0000-000000000000	0a2dd48a-109c-48ca-b7d7-fec3d992ec76	authenticated	authenticated	muhasalahms@gmail.com	$2a$10$QgrM8y.fXvmQDG3ruXlDWespOmHHgx4J39bY1fAfo3UInJ45kPtmG	2026-12-06 21:06:51.598903+00	\N		\N		\N			\N	2026-12-06 22:22:19.466929+00	{"provider": "email", "providers": ["email"]}	{"sub": "0a2dd48a-109c-48ca-b7d7-fec3d992ec76", "email": "muhasalahms@gmail.com", "team_name": "فانتاستك", "display_name": "فانتاستك", "email_verified": true, "phone_verified": false}	\N	2026-12-06 21:06:51.50726+00	2026-12-06 22:22:19.469469+00	\N	\N			\N		0	\N		\N	f	\N	f
00000000-0000-0000-0000-000000000000	b6100fe6-539e-4370-8239-dcfceda7445a	authenticated	authenticated	admin@admin.com	$2a$10$.UuooLkj0L0/LPCF/MfckeUqblUv0g1RXn4MX66LNMgn6b1dEZE12	2026-12-06 15:25:27.054887+00	\N		\N		\N			\N	2026-12-07 08:34:07.707433+00	{"provider": "email", "providers": ["email"]}	{"name": "Admin", "batch": "كادر", "username": "admin", "team_name": "Admin", "display_name": "Admin", "email_verified": true}	\N	2026-12-06 15:25:27.029957+00	2026-12-11 20:19:35.690162+00	\N	\N			\N		0	\N		\N	f	\N	f
\.


--
-- Data for Name: profiles; Type: TABLE DATA; Schema: app; Owner: postgres
--

COPY app.profiles (id, username, display_name, batch, role, language, avatar_url, created_at, updated_at) FROM stdin;
b6100fe6-539e-4370-8239-dcfceda7445a	admin	Admin	كادر	admin	ar	\N	2026-12-06 15:25:27.02882+00	2026-12-06 15:25:30.934035+00
0a2dd48a-109c-48ca-b7d7-fec3d992ec76	player_9a3ebd26	فانتاستك	Batch 00	manager	ar	\N	2026-12-06 21:06:51.505308+00	2026-12-06 21:06:51.505308+00
\.


--
-- Data for Name: entries; Type: TABLE DATA; Schema: app; Owner: postgres
--

COPY app.entries (id, user_id, name, total_points, free_transfers_bank, chip_wildcard_gw, chip_bench_boost_gw, chip_triple_captain_gw, joined_gw, created_at, chip_free_hit_gw) FROM stdin;
6bd8481e-d5c9-4d5e-be0e-32d76765b719	b6100fe6-539e-4370-8239-dcfceda7445a	hi	0	1	\N	\N	\N	1	2026-12-07 08:27:11.380635+00	\N
\.


--
-- Data for Name: uni_squads; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.uni_squads (id, user_id, name, bank, free_transfers, created_at, updated_at) FROM stdin;
1e83b174-941d-435c-b651-b7d5131c99c0	b6100fe6-539e-4370-8239-dcfceda7445a	فانتاستك	9.7	1	2026-12-06 22:12:52.567307+00	2026-12-06 22:12:52.567307+00
c4d545e2-8536-4c3a-aeb0-4f48d4e06029	0a2dd48a-109c-48ca-b7d7-fec3d992ec76	فانتاستك	13.5	0	2026-12-06 22:10:14.308389+00	2026-12-06 22:11:42.020808+00
\.


--
-- Data for Name: uni_league_members; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.uni_league_members (id, league_id, squad_id, joined_at) FROM stdin;
\.


--
-- Data for Name: uni_player_stats; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.uni_player_stats (id, gameweek_id, player_id, minutes, goals, assists, clean_sheet, yellow_cards, red_cards, points, created_at) FROM stdin;
\.


--
-- Data for Name: uni_squad_players; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.uni_squad_players (id, squad_id, player_id, is_starter, is_captain, is_vice, sub_order, purchase_price, created_at, slot) FROM stdin;
20f9838c-bf80-48fe-af00-c09f0865ff25	1e83b174-941d-435c-b651-b7d5131c99c0	2c0bd6c4-44cc-444f-9cb0-c8630700b986	t	t	f	\N	4.5	2026-12-06 22:12:52.567307+00	1
6c015ef6-cc2b-4c1b-9c8b-a9d9f6a47265	1e83b174-941d-435c-b651-b7d5131c99c0	fe0aa20b-d777-43fd-8134-9c4248545a67	t	f	t	\N	4.9	2026-12-06 22:12:52.567307+00	2
6d6c8a49-7b51-417e-9a6b-a3228b24cbcf	1e83b174-941d-435c-b651-b7d5131c99c0	5cffa6b1-4ed8-4f9f-bedb-15ab4f8cfa21	t	f	f	\N	5.2	2026-12-06 22:12:52.567307+00	3
63c3b13e-f4b9-438e-8241-8dbe18640e08	1e83b174-941d-435c-b651-b7d5131c99c0	ba11c016-a840-4d7d-9705-fc645076f3e6	t	f	f	\N	6.2	2026-12-06 22:12:52.567307+00	4
3d772677-a429-45eb-b06f-d83d2500e409	1e83b174-941d-435c-b651-b7d5131c99c0	0438021d-dc5f-4990-8507-3ee0e7827a4a	t	f	f	\N	5.0	2026-12-06 22:12:52.567307+00	5
f8f4abc0-6a50-4351-9be5-a6f0037b0458	1e83b174-941d-435c-b651-b7d5131c99c0	b7ad538c-fcfa-463c-a5ba-2c951220dd9f	t	f	f	\N	6.2	2026-12-06 22:12:52.567307+00	6
d61b2098-af24-41b1-a510-3e79ccffa54b	1e83b174-941d-435c-b651-b7d5131c99c0	bcab5714-b121-4305-a459-6c5dcde97964	t	f	f	\N	6.0	2026-12-06 22:12:52.567307+00	7
04c1ab33-fe8d-4e8f-8f0d-04e9e2bee740	1e83b174-941d-435c-b651-b7d5131c99c0	56aee800-64cd-4730-83f2-ec6962c01bdb	t	f	f	\N	6.0	2026-12-06 22:12:52.567307+00	8
f410642d-a300-42c9-a5f4-4a8667c61e88	1e83b174-941d-435c-b651-b7d5131c99c0	5667a487-f9bc-4b1d-864f-79150e6ae6a4	t	f	f	\N	5.8	2026-12-06 22:12:52.567307+00	9
55d154a7-31ea-4a1f-90a7-1a4f15fa768d	1e83b174-941d-435c-b651-b7d5131c99c0	787e690a-4320-487f-9b86-caa586cfa875	t	f	f	\N	5.0	2026-12-06 22:12:52.567307+00	10
9b00a5bb-25b8-4a20-897a-383d4a62c4fc	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	5cffa6b1-4ed8-4f9f-bedb-15ab4f8cfa21	t	f	f	\N	5.2	2026-12-06 22:10:14.308389+00	2
dbb4c342-9bc5-430c-ab08-43660dba4225	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	787e690a-4320-487f-9b86-caa586cfa875	t	f	f	\N	5.0	2026-12-06 22:10:14.308389+00	3
bc65891c-0eb3-4b10-9440-6eddd4012c46	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	0438021d-dc5f-4990-8507-3ee0e7827a4a	t	f	f	\N	5.0	2026-12-06 22:10:14.308389+00	4
09df9729-5d2b-4583-ac2b-cd6989231c3b	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	6551f862-aec6-428a-96dd-4f285a14ad81	t	f	f	\N	4.9	2026-12-06 22:10:14.308389+00	5
763a17cd-87e8-49be-ba79-a29aceb100c0	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	56aee800-64cd-4730-83f2-ec6962c01bdb	t	t	f	\N	6.0	2026-12-06 22:10:14.308389+00	6
1f5d509d-7ae7-4900-87a3-1f9c9b07dda8	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	5667a487-f9bc-4b1d-864f-79150e6ae6a4	t	f	f	\N	5.8	2026-12-06 22:10:14.308389+00	8
08e05e84-a304-4cb6-adda-14078cc3a96e	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	272d02ea-3549-4ad2-bd66-da9eea70b435	t	f	f	\N	5.6	2026-12-06 22:10:14.308389+00	9
5d16bcf8-0254-4633-8749-652beac017d6	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	638ac259-466b-4da8-8075-7486a1f0b489	t	f	t	\N	9.0	2026-12-06 22:10:14.308389+00	10
713fda8d-b301-4613-9f36-aed18af93bbd	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	e9a8e4cc-bcbb-44d5-93e0-d46a3803af1e	f	f	f	1	4.5	2026-12-06 22:10:14.308389+00	12
dd6ff1f5-036e-4270-99b2-3315f976b43b	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	fe0aa20b-d777-43fd-8134-9c4248545a67	f	f	f	2	4.9	2026-12-06 22:10:14.308389+00	13
f5d674ac-ef59-4e31-bc3a-0d0c084f61f9	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	aee74460-3d6e-4e2c-bbd2-277b7a91a543	f	f	f	3	5.6	2026-12-06 22:10:14.308389+00	14
2deecac7-6234-43a3-ae8b-c3023377cbf7	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	e7673035-9992-4a76-a524-8b351da1216e	f	f	f	4	8.5	2026-12-06 22:10:14.308389+00	15
91a9a0df-2c27-4cbf-98ea-c874f8a716b1	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	824a40b6-d043-4e08-b675-41889fde7e14	t	f	f	\N	4.0	2026-12-06 22:11:31.595544+00	1
9198fef0-a62a-45b4-8f67-ded2a73780b5	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	fe1e5ddf-f5eb-424a-97e2-e90c6a249daa	t	f	f	\N	5.0	2026-12-06 22:11:31.595544+00	7
29c646d7-8cac-4fe2-9803-adad9aeab801	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	783fb679-6b1d-4220-8e31-711dfe5fe7c8	t	f	f	\N	7.5	2026-12-06 22:11:42.020808+00	11
66d0046c-1797-4d76-9720-db9c8e2cec10	1e83b174-941d-435c-b651-b7d5131c99c0	89fea0ef-478a-4dde-9cec-79f8ea368536	t	f	f	\N	9.0	2026-12-06 22:12:52.567307+00	11
c47254ab-98ca-4508-b0d2-b1456cfa4dd5	1e83b174-941d-435c-b651-b7d5131c99c0	e9a8e4cc-bcbb-44d5-93e0-d46a3803af1e	f	f	f	1	4.5	2026-12-06 22:12:52.567307+00	12
c0fe31ee-f6c9-49c4-aefd-ccb232347e27	1e83b174-941d-435c-b651-b7d5131c99c0	fb8e307d-c7e3-4f0c-af41-ae09292be71b	f	f	f	2	5.0	2026-12-06 22:12:52.567307+00	13
bb6297a2-86f8-42c8-a4d7-35e7348147f8	1e83b174-941d-435c-b651-b7d5131c99c0	559cc252-c9c9-4e87-a8b2-e0418f0cce8e	f	f	f	3	8.5	2026-12-06 22:12:52.567307+00	14
3e0458b8-cca7-4fd2-94e3-0a308f7f3f18	1e83b174-941d-435c-b651-b7d5131c99c0	e7673035-9992-4a76-a524-8b351da1216e	f	f	f	4	8.5	2026-12-06 22:12:52.567307+00	15
\.


--
-- Data for Name: uni_squad_results; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.uni_squad_results (gameweek_id, squad_id, base_points, points_hit, total_points, auto_subs, calculated_at) FROM stdin;
ac77bbbb-611c-45c2-ba4f-20364ab78915	1e83b174-941d-435c-b651-b7d5131c99c0	0	0	0	0	2026-12-06 22:17:13.746625+00
ac77bbbb-611c-45c2-ba4f-20364ab78915	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	0	8	-8	0	2026-12-06 22:17:13.746625+00
\.


--
-- Data for Name: uni_transfers; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.uni_transfers (id, squad_id, gameweek_id, player_out_id, player_in_id, price_out, price_in, points_hit, created_at) FROM stdin;
891d9ce6-be29-4051-a3b9-92bacd52d836	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	ac77bbbb-611c-45c2-ba4f-20364ab78915	2c0bd6c4-44cc-444f-9cb0-c8630700b986	824a40b6-d043-4e08-b675-41889fde7e14	4.5	4.0	0	2026-12-06 22:11:31.595544+00
523ebb29-eaeb-4776-99c8-359400663bcc	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	ac77bbbb-611c-45c2-ba4f-20364ab78915	87a4d787-c597-4d4d-8e40-6f7e6b16b723	fe1e5ddf-f5eb-424a-97e2-e90c6a249daa	6.0	5.0	4	2026-12-06 22:11:31.595544+00
01c29d18-750a-4cd8-b5a4-634711b1e2fb	c4d545e2-8536-4c3a-aeb0-4f48d4e06029	ac77bbbb-611c-45c2-ba4f-20364ab78915	89fea0ef-478a-4dde-9cec-79f8ea368536	783fb679-6b1d-4220-8e31-711dfe5fe7c8	9.0	7.5	4	2026-12-06 22:11:42.020808+00
\.


--
-- PostgreSQL database dump complete
--

\unrestrict KjuLzihz84CxBgMISDTouf4ccdWUgC7jqOpp9f0pPLbaXXfA0JbrG6IptVL5KOe

