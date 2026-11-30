--liquibase formatted sql

--changeset energy-effect:V8-1 splitStatements:false

SET NAMES utf8mb4

--changeset energy-effect:V8-2 splitStatements:false
SET time_zone = '+03:00'

--changeset energy-effect:V8-3 splitStatements:false

DROP FUNCTION IF EXISTS fn_sim_spent_rub

--changeset energy-effect:V8-4 splitStatements:false
CREATE FUNCTION fn_sim_spent_rub(p_session_id BIGINT UNSIGNED)
RETURNS DECIMAL(12,2)
READS SQL DATA
COMMENT 'Потрачено рублей на меры за прохождение симулятора'
BEGIN
    DECLARE v_sum DECIMAL(12,2);

    SELECT COALESCE(SUM(sa.cost_rub), 0)
      INTO v_sum
      FROM simulation_step ss
      JOIN saving_action sa ON sa.id = ss.saving_action_id
     WHERE ss.session_id = p_session_id;

    RETURN v_sum;
END

--changeset energy-effect:V8-5 splitStatements:false

DROP FUNCTION IF EXISTS fn_sim_comfort

--changeset energy-effect:V8-6 splitStatements:false
CREATE FUNCTION fn_sim_comfort(p_session_id BIGINT UNSIGNED)
RETURNS SMALLINT UNSIGNED
READS SQL DATA
COMMENT 'Суммарный ущерб комфорту за прохождение симулятора'
BEGIN
    DECLARE v_sum SMALLINT UNSIGNED;

    SELECT COALESCE(SUM(sa.comfort_cost), 0)
      INTO v_sum
      FROM simulation_step ss
      JOIN saving_action sa ON sa.id = ss.saving_action_id
     WHERE ss.session_id = p_session_id;

    RETURN v_sum;
END

--changeset energy-effect:V8-7 splitStatements:false

DROP FUNCTION IF EXISTS fn_sim_comfort_limit

--changeset energy-effect:V8-8 splitStatements:false
CREATE FUNCTION fn_sim_comfort_limit()
RETURNS SMALLINT UNSIGNED
DETERMINISTIC
COMMENT 'Сколько мер со снижением комфорта допустимо за прохождение'
BEGIN
    RETURN 3;
END

--changeset energy-effect:V8-9 splitStatements:false

DROP PROCEDURE IF EXISTS sp_finish_simulation

--changeset energy-effect:V8-10 splitStatements:false
CREATE PROCEDURE sp_finish_simulation(
    p_session_id  BIGINT UNSIGNED,
    OUT p_xp       INT UNSIGNED,
    OUT p_coins    INT UNSIGNED,
    OUT p_grade    VARCHAR(32),
    OUT p_saved_pct DECIMAL(6,2),
    OUT p_target    DECIMAL(6,2)
)
COMMENT 'Закрыть прохождение комнаты, начислить XP/монеты, определить оценку'
BEGIN
    DECLARE v_player_id  BIGINT UNSIGNED;
    DECLARE v_room_id    INT UNSIGNED;
    DECLARE v_status     VARCHAR(16);
    DECLARE v_baseline   DECIMAL(14,3);
    DECLARE v_current    DECIMAL(14,3);
    DECLARE v_unlocked   INT UNSIGNED DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT player_id, room_id, status INTO v_player_id, v_room_id, v_status
      FROM game_session
     WHERE id = p_session_id
       FOR UPDATE;

    IF v_player_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Сессия не найдена';
    END IF;

    SELECT fn_room_consumption(v_room_id, 1) INTO v_baseline;

    SELECT COALESCE(
               (SELECT ss.kwh_after
                  FROM simulation_step ss
                 WHERE ss.session_id = p_session_id
                 ORDER BY ss.step_no DESC
                 LIMIT 1),
               v_baseline
           )
      INTO v_current;

    IF v_baseline > 0 THEN
        SET p_saved_pct = (v_baseline - v_current) / v_baseline * 100;
    ELSE
        SET p_saved_pct = 0;
    END IF;

    SELECT target_saving_pct INTO p_target
      FROM room WHERE id = v_room_id;

    IF p_saved_pct >= p_target + 8 THEN
        SET p_grade = 'Эксперт';
    ELSEIF p_saved_pct >= p_target THEN
        SET p_grade = 'Энергетик';
    ELSEIF p_saved_pct > 0 THEN
        SET p_grade = 'Бережливый';
    ELSE
        SET p_grade = 'Новичок';
    END IF;

    SET p_xp = FLOOR(p_saved_pct * 3) + IF(p_saved_pct >= p_target, 30, 0);

    SET p_coins = LEAST(FLOOR(((v_baseline - v_current) * 365 * 5) / 200), 20)
                  + IF(p_saved_pct >= p_target, 10, 0);

    IF v_status = 'ACTIVE' THEN
        UPDATE game_session
           SET status        = 'FINISHED',
               finished_at   = NOW(),
               score         = p_xp,
               xp_earned     = p_xp,
               coins_earned  = p_coins
         WHERE id = p_session_id;

        UPDATE player
           SET xp    = xp + p_xp,
               coins = coins + p_coins,
               last_seen_at = NOW()
         WHERE id = v_player_id;
    END IF;

    COMMIT;

    CALL sp_recalc_player_level(v_player_id);
    CALL sp_unlock_achievements(v_player_id, v_unlocked);
END

--changeset energy-effect:V8-11 splitStatements:false

DROP PROCEDURE IF EXISTS sp_recalc_simulation_steps

--changeset energy-effect:V8-12 splitStatements:false
CREATE PROCEDURE sp_recalc_simulation_steps(
    p_session_id BIGINT UNSIGNED,
    p_tariff     DECIMAL(10,4)
)
COMMENT 'Пересчитать потребление и экономию по всем шагам прохождения'
BEGIN
    DECLARE v_room_id   INT UNSIGNED;
    DECLARE v_baseline  DECIMAL(14,3);
    DECLARE v_prev      DECIMAL(14,3);
    DECLARE v_gain      DECIMAL(12,3);
    DECLARE v_after     DECIMAL(14,3);
    DECLARE v_step      SMALLINT UNSIGNED;
    DECLARE v_appliance INT UNSIGNED;
    DECLARE v_action    INT UNSIGNED;
    DECLARE v_done      INT DEFAULT 0;

    DECLARE cur CURSOR FOR
        SELECT step_no, appliance_id, saving_action_id
          FROM simulation_step
         WHERE session_id = p_session_id
         ORDER BY step_no;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    SELECT room_id INTO v_room_id
      FROM game_session
     WHERE id = p_session_id;

    SET v_baseline = fn_room_consumption(v_room_id, 1);
    SET v_prev     = v_baseline;

    OPEN cur;
    read_loop: LOOP
        FETCH cur INTO v_step, v_appliance, v_action;
        IF v_done = 1 THEN
            LEAVE read_loop;
        END IF;

        SELECT COALESCE(MAX(gain_kwh_per_year), 0) INTO v_gain
          FROM appliance_saving_action
         WHERE appliance_id = v_appliance
           AND saving_action_id = v_action;

        SET v_after = GREATEST(v_baseline * 0.35, v_prev - v_gain / 365);

        UPDATE simulation_step
           SET kwh_before = v_prev,
               kwh_after  = v_after,
               saving_kwh = v_prev - v_after,
               saving_rub = (v_prev - v_after) * 365 * p_tariff
         WHERE session_id = p_session_id
           AND step_no = v_step;

        SET v_prev = v_after;
    END LOOP;
    CLOSE cur;
END
