--liquibase formatted sql

--changeset energy-effect:V3-1 splitStatements:false

DROP FUNCTION IF EXISTS fn_player_level

--changeset energy-effect:V3-2 splitStatements:false
CREATE FUNCTION fn_player_level(p_xp INT UNSIGNED)
RETURNS SMALLINT UNSIGNED
DETERMINISTIC
COMMENT 'Номер уровня по накопленному XP'
BEGIN
    RETURN LEAST(50, FLOOR(SQRT(GREATEST(COALESCE(p_xp, 0), 0) / 100)) + 1);
END

--changeset energy-effect:V3-3 splitStatements:false

DROP FUNCTION IF EXISTS fn_next_review_at

--changeset energy-effect:V3-4 splitStatements:false
CREATE FUNCTION fn_next_review_at(
    p_ease_factor DECIMAL(4,2),
    p_interval    SMALLINT UNSIGNED,
    p_is_correct  TINYINT,
    p_repetitions SMALLINT UNSIGNED
)
RETURNS SMALLINT UNSIGNED
DETERMINISTIC
COMMENT 'Новый интервал повторения в днях по алгоритму SM-2'
BEGIN
    DECLARE v_ease DECIMAL(4,2);
    DECLARE v_next INT;

    IF p_is_correct = 0 THEN
        RETURN 1;
    END IF;

    IF p_repetitions <= 0 THEN
        RETURN 1;
    ELSEIF p_repetitions = 1 THEN
        RETURN 3;
    ELSEIF p_repetitions = 2 THEN
        RETURN 7;
    END IF;

    SET v_ease = LEAST(3.50, GREATEST(1.30, COALESCE(p_ease_factor, 2.50)));
    SET v_next = ROUND(GREATEST(p_interval, 1) * v_ease);

    RETURN LEAST(3650, GREATEST(v_next, 1));
END

--changeset energy-effect:V3-5 splitStatements:false

DROP FUNCTION IF EXISTS fn_room_consumption

--changeset energy-effect:V3-6 splitStatements:false
CREATE FUNCTION fn_room_consumption(p_room_id INT UNSIGNED, p_days SMALLINT UNSIGNED)
RETURNS DECIMAL(14,3)
READS SQL DATA
COMMENT 'Расход комнаты за N дней, кВт·ч'
BEGIN
    DECLARE v_kwh DECIMAL(14,3);

    SELECT COALESCE(SUM(
               ra.quantity * (
                   a.power_watts * COALESCE(ra.hours_override, a.daily_hours)
                 + a.standby_watts * (24 - COALESCE(ra.hours_override, a.daily_hours))
               ) / 1000.0 * GREATEST(COALESCE(p_days, 0), 0)
           ), 0)
      INTO v_kwh
      FROM room_appliance ra
      JOIN appliance a ON a.id = ra.appliance_id
     WHERE ra.room_id = p_room_id
       AND ra.is_online = 1;

    RETURN ROUND(v_kwh, 3);
END

--changeset energy-effect:V3-7 splitStatements:false

DROP FUNCTION IF EXISTS fn_room_cost_rub

--changeset energy-effect:V3-8 splitStatements:false
CREATE FUNCTION fn_room_cost_rub(
    p_room_id INT UNSIGNED,
    p_days    SMALLINT UNSIGNED,
    p_tariff  DECIMAL(8,4)
)
RETURNS DECIMAL(14,2)
READS SQL DATA
COMMENT 'Стоимость расхода комнаты за N дней по тарифу'
BEGIN
    RETURN ROUND(fn_room_consumption(p_room_id, p_days) * COALESCE(p_tariff, 0), 2);
END

--changeset energy-effect:V3-9 splitStatements:false

DROP PROCEDURE IF EXISTS sp_apply_answer

--changeset energy-effect:V3-10 splitStatements:false
CREATE PROCEDURE sp_apply_answer(
    IN  p_session_id    BIGINT UNSIGNED,
    IN  p_question_id   INT UNSIGNED,
    IN  p_is_correct    TINYINT,
    IN  p_response_ms   INT UNSIGNED,
    IN  p_option_ids    JSON,
    IN  p_numeric_given DECIMAL(12,4),
    OUT p_answer_id     BIGINT UNSIGNED
)
COMMENT 'Записать ответ, обновить прогресс SM-2, начислить баллы'
BEGIN
    DECLARE v_player_id     BIGINT UNSIGNED;
    DECLARE v_base_points   SMALLINT UNSIGNED;
    DECLARE v_ease          DECIMAL(4,2)      DEFAULT 2.50;
    DECLARE v_interval      SMALLINT UNSIGNED DEFAULT 0;
    DECLARE v_repetitions   SMALLINT UNSIGNED DEFAULT 0;
    DECLARE v_streak        SMALLINT UNSIGNED DEFAULT 0;
    DECLARE v_wrong         SMALLINT UNSIGNED DEFAULT 0;
    DECLARE v_new_interval  SMALLINT UNSIGNED;
    DECLARE v_new_ease      DECIMAL(4,2);
    DECLARE v_points        SMALLINT UNSIGNED;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT gs.player_id INTO v_player_id
      FROM game_session gs
     WHERE gs.id = p_session_id
       AND gs.status = 'ACTIVE';

    IF v_player_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Сессия не найдена или уже завершена';
    END IF;

    SELECT qp.ease_factor, qp.interval_days, qp.repetitions, qp.correct_streak, qp.wrong_count
      INTO v_ease, v_interval, v_repetitions, v_streak, v_wrong
      FROM question_progress qp
     WHERE qp.player_id = v_player_id
       AND qp.question_id = p_question_id;

    SET v_ease        = COALESCE(v_ease, 2.50);
    SET v_interval    = COALESCE(v_interval, 0);
    SET v_repetitions = COALESCE(v_repetitions, 0);
    SET v_streak      = COALESCE(v_streak, 0);
    SET v_wrong       = COALESCE(v_wrong, 0);

    SELECT d.base_points INTO v_points
      FROM question q
      JOIN difficulty_level d ON d.id = q.difficulty_level_id
     WHERE q.id = p_question_id;

    SET v_points = COALESCE(v_points, 0);
    IF p_is_correct = 0 THEN
        SET v_points = 0;
    END IF;

    INSERT INTO player_answer
        (session_id, question_id, is_correct, response_ms, points_awarded, numeric_given)
    VALUES
        (p_session_id, p_question_id, p_is_correct, COALESCE(p_response_ms, 0), v_points, p_numeric_given);

    SET p_answer_id = LAST_INSERT_ID();

    IF p_option_ids IS NOT NULL THEN
        INSERT INTO player_answer_option (player_answer_id, option_id)
        SELECT p_answer_id, jt.option_id
          FROM JSON_TABLE(
                   p_option_ids, '$[*]'
                   COLUMNS (option_id INT PATH '$')
               ) AS jt;
    END IF;

    SET v_new_interval = fn_next_review_at(v_ease, v_interval, p_is_correct, v_repetitions);

    IF p_is_correct = 1 THEN
        SET v_repetitions = v_repetitions + 1;
        SET v_streak      = v_streak + 1;
        SET v_new_ease    = LEAST(3.50, v_ease + 0.10);
    ELSE
        SET v_repetitions = 0;
        SET v_streak      = 0;
        SET v_wrong       = v_wrong + 1;
        SET v_new_ease    = GREATEST(1.30, v_ease - 0.20);
    END IF;

    INSERT INTO question_progress
        (player_id, question_id, ease_factor, interval_days, repetitions,
         correct_streak, wrong_count, last_answered_at, next_review_at)
    VALUES
        (v_player_id, p_question_id, v_new_ease, v_new_interval, v_repetitions,
         v_streak, v_wrong, NOW(), DATE_ADD(NOW(), INTERVAL v_new_interval DAY))
    ON DUPLICATE KEY UPDATE
        ease_factor      = v_new_ease,
        interval_days    = v_new_interval,
        repetitions      = v_repetitions,
        correct_streak   = v_streak,
        wrong_count      = v_wrong,
        last_answered_at = NOW(),
        next_review_at   = DATE_ADD(NOW(), INTERVAL v_new_interval DAY);

    UPDATE game_session
       SET score = score + v_points
     WHERE id = p_session_id;

    COMMIT;
END

--changeset energy-effect:V3-11 splitStatements:false

DROP PROCEDURE IF EXISTS sp_finish_session

--changeset energy-effect:V3-12 splitStatements:false
CREATE PROCEDURE sp_finish_session(
    p_session_id BIGINT UNSIGNED,
    OUT p_score      INT UNSIGNED,
    OUT p_xp_earned  INT UNSIGNED,
    OUT p_coins      INT UNSIGNED
)
COMMENT 'Закрыть сессию, начислить XP/монеты, проверить достижения'
BEGIN
    DECLARE v_player_id BIGINT UNSIGNED;
    DECLARE v_status    VARCHAR(16);
    DECLARE v_correct   SMALLINT UNSIGNED DEFAULT 0;
    DECLARE v_wrong     SMALLINT UNSIGNED DEFAULT 0;
    DECLARE v_unlocked  INT UNSIGNED DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT player_id, status INTO v_player_id, v_status
      FROM game_session
     WHERE id = p_session_id
     FOR UPDATE;

    IF v_player_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Сессия не найдена';
    END IF;

    SELECT COALESCE(SUM(is_correct = 1), 0),
           COALESCE(SUM(is_correct = 0), 0)
      INTO v_correct, v_wrong
      FROM player_answer
     WHERE session_id = p_session_id;

    SET p_score     = COALESCE((SELECT score FROM game_session WHERE id = p_session_id), 0);
    SET p_xp_earned = p_score;
    SET p_coins     = FLOOR(p_score / 10) + IF(v_wrong = 0 AND v_correct > 0, 5, 0);

    UPDATE game_session
       SET status        = 'FINISHED',
           finished_at   = NOW(),
           correct_count = v_correct,
           wrong_count   = v_wrong,
           xp_earned     = p_xp_earned,
           coins_earned  = p_coins
     WHERE id = p_session_id;

    UPDATE player
       SET xp         = xp + p_xp_earned,
           coins      = coins + p_coins,
           last_seen_at = NOW()
     WHERE id = v_player_id;

    COMMIT;

    CALL sp_recalc_player_level(v_player_id);
    CALL sp_unlock_achievements(v_player_id, v_unlocked);
END

--changeset energy-effect:V3-13 splitStatements:false

DROP PROCEDURE IF EXISTS sp_recalc_player_level

--changeset energy-effect:V3-14 splitStatements:false
CREATE PROCEDURE sp_recalc_player_level(p_player_id BIGINT UNSIGNED)
COMMENT 'Пересчитать level_no игрока по накопленному XP'
BEGIN
    UPDATE player
       SET level_no = fn_player_level(xp)
     WHERE id = p_player_id
       AND level_no <> fn_player_level(xp);
END

--changeset energy-effect:V3-15 splitStatements:false

DROP PROCEDURE IF EXISTS sp_unlock_achievements

--changeset energy-effect:V3-16 splitStatements:false
CREATE PROCEDURE sp_unlock_achievements(
    p_player_id BIGINT UNSIGNED,
    OUT p_unlocked_count INT UNSIGNED
)
COMMENT 'Проверить и выдать достижения по всем критериям'
BEGIN
    DECLARE v_inserted INT UNSIGNED DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    INSERT INTO player_achievement (player_id, achievement_id, progress_value)
    SELECT p_player_id, a.id, s.metric_value
      FROM achievement a
      JOIN (
            SELECT 'TOTAL_CORRECT' AS criterion,
                   COALESCE(SUM(pa.is_correct), 0) AS metric_value
              FROM player_answer pa
              JOIN game_session gs ON gs.id = pa.session_id
             WHERE gs.player_id = p_player_id
            UNION ALL
            SELECT 'STREAK',
                   COALESCE(MAX(qp.correct_streak), 0)
              FROM question_progress qp
             WHERE qp.player_id = p_player_id
            UNION ALL
            SELECT 'SESSIONS_FINISHED',
                   COALESCE(SUM(gs.status = 'FINISHED'), 0)
              FROM game_session gs
             WHERE gs.player_id = p_player_id
            UNION ALL
            SELECT 'KWH_SAVED',
                   COALESCE(ROUND(SUM(ss.saving_kwh), 2), 0)
              FROM simulation_step ss
              JOIN game_session gs ON gs.id = ss.session_id
             WHERE gs.player_id = p_player_id
            UNION ALL
            SELECT 'COINS_EARNED',
                   COALESCE(MAX(p.coins), 0)
              FROM player p
             WHERE p.id = p_player_id
            UNION ALL
            SELECT 'TOPIC_MASTERY',
                   COALESCE(MAX(cm.mastery_pct), 0)
              FROM v_category_mastery cm
             WHERE cm.player_id = p_player_id
            UNION ALL
            SELECT 'LEVEL_REACHED',
                   COALESCE(MAX(p.level_no), 0)
              FROM player p
             WHERE p.id = p_player_id
            UNION ALL
            SELECT 'PERFECT_SESSION',
                   COALESCE(SUM(gs.correct_count > 0 AND gs.wrong_count = 0), 0)
              FROM game_session gs
             WHERE gs.player_id = p_player_id
       ) s ON s.criterion = a.criterion
     WHERE s.metric_value >= a.threshold
       AND NOT EXISTS (
             SELECT 1 FROM player_achievement pa2
              WHERE pa2.player_id = p_player_id
                AND pa2.achievement_id = a.id
           );

    SET v_inserted = ROW_COUNT();

    UPDATE player
       SET coins = coins + COALESCE((
               SELECT SUM(a.reward_coins)
                 FROM player_achievement pa
                 JOIN achievement a ON a.id = pa.achievement_id
                WHERE pa.player_id = p_player_id
                  AND pa.reward_claimed = 0
           ), 0),
           xp = xp + COALESCE((
               SELECT SUM(a.reward_xp)
                 FROM player_achievement pa
                 JOIN achievement a ON a.id = pa.achievement_id
                WHERE pa.player_id = p_player_id
                  AND pa.reward_claimed = 0
           ), 0)
     WHERE id = p_player_id;

    UPDATE player_achievement
       SET reward_claimed = 1
     WHERE player_id = p_player_id;

    SET p_unlocked_count = v_inserted;

    COMMIT;
END
