--liquibase formatted sql

--changeset energy-effect:seed-11-1 splitStatements:false

SET NAMES utf8mb4

--changeset energy-effect:seed-11-2 splitStatements:false

DROP PROCEDURE IF EXISTS sp_seed_demo_session

--changeset energy-effect:seed-11-3 splitStatements:false
CREATE PROCEDURE sp_seed_demo_session(
    IN p_player BIGINT UNSIGNED,
    IN p_cat    INT UNSIGNED,
    IN p_skill  SMALLINT
)
BEGIN
    DECLARE v_session BIGINT UNSIGNED;
    DECLARE v_qid     INT UNSIGNED;
    DECLARE v_type    VARCHAR(16);
    DECLARE v_ans     DECIMAL(12,4);
    DECLARE v_numeric DECIMAL(12,4);
    DECLARE v_opts    JSON;
    DECLARE v_ms      INT UNSIGNED;
    DECLARE v_pos     SMALLINT UNSIGNED DEFAULT 0;
    DECLARE v_correct TINYINT;
    DECLARE v_aid     BIGINT UNSIGNED;
    DECLARE v_done    INT DEFAULT 0;
    DECLARE v_score   INT UNSIGNED;
    DECLARE v_xp      INT UNSIGNED;
    DECLARE v_coins   INT UNSIGNED;

    DECLARE cur_q CURSOR FOR
        SELECT q.id, q.question_type, q.numeric_answer
          FROM question q
          JOIN topic   t ON t.id = q.topic_id
         WHERE t.topic_category_id = p_cat
         ORDER BY q.id
         LIMIT 5;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    INSERT INTO game_session (player_id, mode, topic_category_id, status, question_count)
    VALUES (p_player, 'QUIZ', p_cat, 'ACTIVE', 0);
    SET v_session = LAST_INSERT_ID();

    OPEN cur_q;
    q_loop: LOOP
        FETCH cur_q INTO v_qid, v_type, v_ans;
        IF v_done = 1 THEN LEAVE q_loop; END IF;

        SET v_pos = v_pos + 1;
        INSERT INTO session_question (session_id, question_id, position)
        VALUES (v_session, v_qid, v_pos);

        SET v_correct = IF((v_qid * 7919 + p_player * 104729) MOD 100 < p_skill, 1, 0);

        IF v_type = 'NUMERIC' THEN
            SET v_numeric = IF(v_correct = 1, v_ans, ROUND(v_ans * 1.7, 2));
            SET v_opts    = NULL;
        ELSE
            SET v_numeric = NULL;
            IF v_correct = 1 THEN
                SELECT JSON_ARRAYAGG(id) INTO v_opts
                  FROM answer_option WHERE question_id = v_qid AND is_correct = 1;
            ELSE
                SELECT JSON_ARRAY(MIN(id)) INTO v_opts
                  FROM answer_option WHERE question_id = v_qid AND is_correct = 0;
            END IF;
        END IF;

        SET v_ms = 2000 + (v_qid * 137 + p_player * 31) MOD 20000;

        CALL sp_apply_answer(v_session, v_qid, v_correct, v_ms, v_opts, v_numeric, v_aid);
    END LOOP;
    CLOSE cur_q;

    UPDATE game_session SET question_count = v_pos WHERE id = v_session;
    CALL sp_finish_session(v_session, v_score, v_xp, v_coins);
END

--changeset energy-effect:seed-11-4 splitStatements:false

DROP PROCEDURE IF EXISTS sp_seed_demo_player

--changeset energy-effect:seed-11-5 splitStatements:false
CREATE PROCEDURE sp_seed_demo_player(
    IN p_username      VARCHAR(64),
    IN p_display       VARCHAR(128),
    IN p_skill         SMALLINT,
    IN p_password_hash VARCHAR(255)
)
BEGIN
    DECLARE v_player BIGINT UNSIGNED;
    DECLARE v_cat    INT UNSIGNED;
    DECLARE v_done   INT DEFAULT 0;
    DECLARE v_unlocked INT UNSIGNED;

    DECLARE cur_c CURSOR FOR SELECT id FROM topic_category ORDER BY id;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    INSERT INTO player (username, display_name, password_hash, last_seen_at)
    VALUES (p_username, p_display, p_password_hash, NOW());
    SET @demo_player_id = LAST_INSERT_ID();

    OPEN cur_c;
    c_loop: LOOP
        FETCH cur_c INTO v_cat;
        IF v_done = 1 THEN LEAVE c_loop; END IF;
        CALL sp_seed_demo_session(@demo_player_id, v_cat, p_skill);
    END LOOP;
    CLOSE cur_c;

    CALL sp_unlock_achievements(@demo_player_id, v_unlocked);
END

--changeset energy-effect:seed-11-6 splitStatements:false

DROP PROCEDURE IF EXISTS sp_seed_demo_simulation

--changeset energy-effect:seed-11-7 splitStatements:false
CREATE PROCEDURE sp_seed_demo_simulation(
    IN p_player BIGINT UNSIGNED,
    IN p_room   INT UNSIGNED
)
BEGIN
    DECLARE v_session BIGINT UNSIGNED;
    DECLARE v_before  DECIMAL(14,3);
    DECLARE v_after   DECIMAL(14,3);
    DECLARE v_step    SMALLINT UNSIGNED DEFAULT 0;
    DECLARE v_aid     INT UNSIGNED;
    DECLARE v_sid     INT UNSIGNED;
    DECLARE v_gain    DECIMAL(10,2);
    DECLARE v_done    INT DEFAULT 0;

    DECLARE cur_a CURSOR FOR
        SELECT asa.appliance_id, asa.saving_action_id, asa.gain_kwh_per_year
          FROM appliance_saving_action asa
          JOIN room_appliance ra ON ra.appliance_id = asa.appliance_id
         WHERE ra.room_id = p_room
         GROUP BY asa.appliance_id, asa.saving_action_id, asa.gain_kwh_per_year
         ORDER BY asa.gain_kwh_per_year DESC
         LIMIT 4;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    INSERT INTO game_session (player_id, mode, room_id, status, question_count)
    VALUES (p_player, 'SIMULATION', p_room, 'ACTIVE', 0);
    SET v_session = LAST_INSERT_ID();

    SET v_before = fn_room_consumption(p_room, 1);   -- кВт·ч в сутки
    SET v_after  = v_before;

    OPEN cur_a;
    a_loop: LOOP
        FETCH cur_a INTO v_aid, v_sid, v_gain;
        IF v_done = 1 THEN LEAVE a_loop; END IF;

        SET v_step  = v_step + 1;
        SET v_after = GREATEST(v_after - v_gain / 365.0, v_before * 0.35);

        INSERT INTO simulation_step
            (session_id, step_no, appliance_id, saving_action_id,
             kwh_before, kwh_after, saving_kwh, saving_rub)
        VALUES
            (v_session, v_step, v_aid, v_sid,
             v_before, v_after, ROUND(v_before - v_after, 3),
             ROUND((v_before - v_after) * 365 * 5.0, 2));
    END LOOP;
    CLOSE cur_a;

    UPDATE game_session SET question_count = v_step WHERE id = v_session;
END

--changeset energy-effect:seed-11-8 splitStatements:false

DELETE FROM player
 WHERE username IN ('demo', 'anna', 'ivan', 'olga', 'teacher', 'admin')

--changeset energy-effect:seed-11-9 splitStatements:false

CALL sp_seed_demo_player('demo',  'Пётр Экономный',  75,
    '$2a$10$0xL4vagA8x99vx02682OQuo8o4PVxdpivgED8chXQt/eHUSA2WChe')

--changeset energy-effect:seed-11-10 splitStatements:false
CALL sp_seed_demo_player('anna',  'Анна Свет',       92,
    '$2a$10$SexHCQ41boR/GskKT/Ra4uUcQxlcf2xhkH.Cb2uvjmD10JKZxRY6i')

--changeset energy-effect:seed-11-11 splitStatements:false
CALL sp_seed_demo_player('ivan',  'Иван Начинающий', 48,
    '$2a$10$VNboQwasDAqSJBEio6jE8eQT3.5K7g97o6WPzoa9WJfzECNZOn.y2')

--changeset energy-effect:seed-11-12 splitStatements:false
CALL sp_seed_demo_player('olga',  'Ольга Аудитор',   85,
    '$2a$10$oL2C2UClO7Mzoww4iz159O5yJxw8HLuq8xabkg0dfD4feOytEHvFe')

--changeset energy-effect:seed-11-13 splitStatements:false

INSERT INTO player (username, display_name, email, password_hash, is_guest, role_id, last_seen_at)
VALUES ('teacher', 'Преподаватель И. В.', 'teacher@energy-effect.local',
        '$2a$10$.piaqVdDfSfjHI8I7Tq2QOdVzMpuedUaCHoHCnHnoh6rMfADbsdMy', 0, 2, NOW())

--changeset energy-effect:seed-11-14 splitStatements:false

INSERT INTO player (username, display_name, email, password_hash, is_guest, role_id, last_seen_at)
VALUES ('admin', 'Администратор игры', 'admin@energy-effect.local',
        '$2a$10$2Ax0.vpbg.dvaeXa5s06bOekqxXpHrN5ZAyLmiGprYPGryutoF9o6', 0, 3, NOW())

--changeset energy-effect:seed-11-15 splitStatements:false

CALL sp_seed_demo_simulation(@demo_player_id, 4)

--changeset energy-effect:seed-11-16 splitStatements:false
CALL sp_seed_demo_simulation(@demo_player_id, 5)

--changeset energy-effect:seed-11-17 splitStatements:false

UPDATE player_achievement pa
   JOIN achievement a ON a.id = pa.achievement_id
   SET pa.reward_claimed = 1,
       pa.progress_value = a.threshold
 WHERE pa.reward_claimed = 0

--changeset energy-effect:seed-11-18 splitStatements:false

UPDATE question_progress qp
   SET qp.next_review_at = DATE_SUB(NOW(), INTERVAL 1 DAY)
 WHERE qp.wrong_count > 0
   AND qp.next_review_at > NOW()

--changeset energy-effect:seed-11-19 splitStatements:false

DROP PROCEDURE IF EXISTS sp_seed_demo_session

--changeset energy-effect:seed-11-20 splitStatements:false
DROP PROCEDURE IF EXISTS sp_seed_demo_player

--changeset energy-effect:seed-11-21 splitStatements:false
DROP PROCEDURE IF EXISTS sp_seed_demo_simulation

--changeset energy-effect:seed-11-22 splitStatements:false

SELECT '11_demo.sql — демо-данные загружены' AS status,
       (SELECT COUNT(*) FROM player)          AS players,
       (SELECT COUNT(*) FROM player WHERE role_id = 1) AS learners,
       (SELECT COUNT(*) FROM player WHERE role_id IN (2, 3)) AS staff,
       (SELECT COUNT(*) FROM game_session)    AS sessions,
       (SELECT COUNT(*) FROM player_answer)   AS answers,
       (SELECT COUNT(*) FROM question_progress) AS sm2_rows,
       (SELECT COUNT(*) FROM player_achievement) AS achievements,
       (SELECT COUNT(*) FROM simulation_step) AS simulation_steps,
       (SELECT COUNT(*) FROM notification)    AS notifications
