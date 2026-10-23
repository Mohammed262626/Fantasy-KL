-- KaMSA Fantasy — DEMO PURGE
-- Removes every row created by demo_seed.sql and leaves the real DB untouched.

delete from app.transfers
 where entry_id in (select id from app.entries where name like 'فريق تجريبي%');

-- cascades fixtures, lineups, results, and player stats
delete from app.gameweeks where title like '%تجريبية%';

-- cascades squad players, lineups, results, transfers
delete from app.entries where name like 'فريق تجريبي%';

-- cascades profiles (entries already gone)
delete from auth.users where email like 'demo_%@kamsa.test';
