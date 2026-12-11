--
-- PostgreSQL database dump
--

\restrict 8CmsOI8r68SXIPuNBvfEAzTdhHMZbpszGgal9A9Dm5wxKfx6gudvdhFtmL63DFE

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
-- Data for Name: uni_gameweeks; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.uni_gameweeks (id, number, deadline, is_finished, is_current, created_at, transfers_locked) FROM stdin;
ac77bbbb-611c-45c2-ba4f-20364ab78915	1	2026-12-07 22:34:00+00	t	f	2026-12-06 09:24:16.02203+00	t
0ca678f2-2748-473c-8463-6868b2524c9f	2	2026-12-12 12:30:00+00	f	t	2026-12-06 09:24:16.02203+00	f
8f280107-e231-477c-9ee3-4a363fbe2503	3	2026-12-18 18:00:00+00	f	f	2026-12-06 16:47:09.293902+00	f
\.


--
-- Data for Name: uni_fixtures; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.uni_fixtures (id, gameweek_id, home_club_id, away_club_id, kickoff_at, venue, status, home_goals, away_goals, created_at) FROM stdin;
23de343e-9da7-41e9-8fda-cc5173116392	8f280107-e231-477c-9ee3-4a363fbe2503	72f9fe7e-282a-441a-80ae-243299a94a75	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	2026-12-30 18:00:00+00	University Stadium	played	3	0	2026-12-06 22:16:32.502393+00
79ae77af-8440-474c-8ea9-bf8b11b99752	8f280107-e231-477c-9ee3-4a363fbe2503	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	2026-12-31 18:00:00+00	University Stadium	played	0	0	2026-12-06 22:16:03.487174+00
a2eb24d1-ece1-492b-889e-dff406c75c48	ac77bbbb-611c-45c2-ba4f-20364ab78915	72f9fe7e-282a-441a-80ae-243299a94a75	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	2026-12-08 22:34:00+00	ملعب جامعة كسلا	played	0	0	2026-12-06 09:24:16.02203+00
39bd1581-fccc-489b-9b0b-b604676e12b5	ac77bbbb-611c-45c2-ba4f-20364ab78915	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	2026-12-09 00:34:00+00	ملعب جامعة كسلا	played	0	0	2026-12-06 09:24:16.02203+00
56185226-2b84-4453-b174-b1fccc2223bb	0ca678f2-2748-473c-8463-6868b2524c9f	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	72f9fe7e-282a-441a-80ae-243299a94a75	2026-12-17 13:30:00+00	ملعب جامعة كسلا	scheduled	\N	\N	2026-12-11 20:19:23.606535+00
2cc735e6-440d-4409-9a71-2e4ae973dd84	0ca678f2-2748-473c-8463-6868b2524c9f	58ed1951-1d48-4f64-83a5-8374b11ef2f6	72f9fe7e-282a-441a-80ae-243299a94a75	2026-12-13 13:30:00+00	ملعب جامعة كسلا	scheduled	\N	\N	2026-12-11 20:19:23.606535+00
a74ff4aa-241e-4212-8c0a-7feb6f1a2199	0ca678f2-2748-473c-8463-6868b2524c9f	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	2026-12-12 13:30:00+00	ملعب جامعة كسلا	scheduled	\N	\N	2026-12-11 20:19:23.606535+00
88287704-8ad6-4402-8af5-0a51fab6df79	0ca678f2-2748-473c-8463-6868b2524c9f	58ed1951-1d48-4f64-83a5-8374b11ef2f6	72afa9c6-1721-44d4-a7f8-ff6c3f8c4059	2026-12-15 13:30:00+00	ملعب جامعة كسلا	scheduled	\N	\N	2026-12-11 20:19:23.606535+00
64661d2c-5a22-4a54-afcc-92260a58ffb9	0ca678f2-2748-473c-8463-6868b2524c9f	8bdd1c77-562f-4cfe-b5a1-89728d2d99de	ab3cce4f-e967-4d99-afe9-bceca40a6fac	2026-12-16 13:30:00+00	ملعب جامعة كسلا	scheduled	\N	\N	2026-12-11 20:19:23.606535+00
a82c47ed-c569-4349-ab5d-e31e9aa1c238	0ca678f2-2748-473c-8463-6868b2524c9f	b6e3b9ca-b67f-4a24-aa03-9ec10443a71b	ab3cce4f-e967-4d99-afe9-bceca40a6fac	2026-12-14 13:30:00+00	ملعب جامعة كسلا	scheduled	\N	\N	2026-12-11 20:19:23.606535+00
\.


--
-- PostgreSQL database dump complete
--

\unrestrict 8CmsOI8r68SXIPuNBvfEAzTdhHMZbpszGgal9A9Dm5wxKfx6gudvdhFtmL63DFE

