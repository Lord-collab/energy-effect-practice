--liquibase formatted sql

--changeset energy-effect:V13

CREATE USER IF NOT EXISTS 'energy_app'@'%'   IDENTIFIED BY 'EnergyApp_2026!';
CREATE USER IF NOT EXISTS 'energy_ro'@'%'    IDENTIFIED BY 'EnergyRo_2026!';
CREATE USER IF NOT EXISTS 'energy_admin'@'%' IDENTIFIED BY 'EnergyAdmin_2026!';

GRANT SELECT, INSERT, UPDATE, DELETE ON energy_effect.* TO 'energy_app'@'%';
GRANT EXECUTE ON energy_effect.* TO 'energy_app'@'%';

GRANT SELECT ON energy_effect.* TO 'energy_ro'@'%';
GRANT EXECUTE ON FUNCTION energy_effect.fn_next_review_at      TO 'energy_ro'@'%';
GRANT EXECUTE ON FUNCTION energy_effect.fn_player_level        TO 'energy_ro'@'%';
GRANT EXECUTE ON FUNCTION energy_effect.fn_room_consumption    TO 'energy_ro'@'%';
GRANT EXECUTE ON FUNCTION energy_effect.fn_room_cost_rub       TO 'energy_ro'@'%';
GRANT EXECUTE ON FUNCTION energy_effect.fn_search_vector       TO 'energy_ro'@'%';
GRANT EXECUTE ON FUNCTION energy_effect.fn_sim_comfort         TO 'energy_ro'@'%';
GRANT EXECUTE ON FUNCTION energy_effect.fn_sim_comfort_limit   TO 'energy_ro'@'%';
GRANT EXECUTE ON FUNCTION energy_effect.fn_sim_spent_rub       TO 'energy_ro'@'%';
GRANT EXECUTE ON FUNCTION energy_effect.fn_streak_days         TO 'energy_ro'@'%';

GRANT ALL PRIVILEGES ON energy_effect.* TO 'energy_admin'@'%';

FLUSH PRIVILEGES;
