--liquibase formatted sql

--changeset energy-effect:V9-1 splitStatements:false

SET NAMES utf8mb4

--changeset energy-effect:V9-2 splitStatements:false
SET time_zone = '+03:00'

--changeset energy-effect:V9-3 splitStatements:false

ALTER TABLE player
    ADD COLUMN IF NOT EXISTS jokers TINYINT UNSIGNED NOT NULL DEFAULT 0
        COMMENT 'Купленные джокеры «50/50» в запасе'
        AFTER coins

--changeset energy-effect:V9-4 splitStatements:false

ALTER TABLE game_session
    MODIFY COLUMN mode ENUM('QUIZ','REVIEW','SIMULATION','DAILY')
        NOT NULL DEFAULT 'QUIZ'

--changeset energy-effect:V9-5 splitStatements:false

DROP FUNCTION IF EXISTS fn_streak_days

--changeset energy-effect:V9-6 splitStatements:false
CREATE FUNCTION fn_streak_days(p_player_id BIGINT UNSIGNED)
RETURNS SMALLINT UNSIGNED
READS SQL DATA
COMMENT 'Длина текущей серии дней с ответами (сегодня или до вчера включительно)'
BEGIN
    DECLARE v_day    DATE;
    DECLARE v_streak SMALLINT UNSIGNED DEFAULT 0;

    SET v_day = IF(
        EXISTS(
            SELECT 1
              FROM player_answer pa
              JOIN game_session gs ON gs.id = pa.session_id
             WHERE gs.player_id = p_player_id
               AND DATE(pa.answered_at) = CURDATE()
        ),
        CURDATE(),
        DATE_SUB(CURDATE(), INTERVAL 1 DAY)
    );

    WHILE EXISTS(
        SELECT 1
          FROM player_answer pa
          JOIN game_session gs ON gs.id = pa.session_id
         WHERE gs.player_id = p_player_id
           AND DATE(pa.answered_at) = v_day
    ) DO
        SET v_streak = v_streak + 1;
        SET v_day = DATE_SUB(v_day, INTERVAL 1 DAY);
    END WHILE;

    RETURN v_streak;
END

--changeset energy-effect:V9-7 splitStatements:false

CREATE OR REPLACE VIEW v_daily_questions AS
SELECT question_id, pos
  FROM (
        SELECT q.id AS question_id,
               ROW_NUMBER() OVER (
                   ORDER BY MOD(q.id * 7919 + TO_DAYS(CURDATE()) * 104729, 100003)
               ) AS pos
          FROM question q
         WHERE q.is_published = 1
       ) ranked
 WHERE pos <= 5

--changeset energy-effect:V9-8 splitStatements:false

DROP PROCEDURE IF EXISTS sp_buy_joker

--changeset energy-effect:V9-9 splitStatements:false
CREATE PROCEDURE sp_buy_joker(
    IN  p_player_id BIGINT UNSIGNED,
    OUT p_ok        TINYINT,
    OUT p_coins     INT UNSIGNED,
    OUT p_jokers    TINYINT UNSIGNED
)
COMMENT 'Купить джокер 50/50 за 200 монет'
BEGIN
    DECLARE v_price INT UNSIGNED DEFAULT 200;
    DECLARE v_max   TINYINT UNSIGNED DEFAULT 5;

    SET p_ok = 0;
    SELECT coins, jokers INTO p_coins, p_jokers
      FROM player WHERE id = p_player_id;

    IF p_jokers < v_max AND p_coins >= v_price THEN
        UPDATE player
           SET coins = coins - v_price,
               jokers = jokers + 1
         WHERE id = p_player_id;

        SET p_coins  = p_coins - v_price;
        SET p_jokers = p_jokers + 1;
        SET p_ok     = 1;
    END IF;
END

--changeset energy-effect:V9-10 splitStatements:false

DROP PROCEDURE IF EXISTS sp_use_joker

--changeset energy-effect:V9-11 splitStatements:false
CREATE PROCEDURE sp_use_joker(
    IN  p_player_id BIGINT UNSIGNED,
    OUT p_ok        TINYINT,
    OUT p_jokers    TINYINT UNSIGNED
)
COMMENT 'Списать один джокер при использовании в викторине'
BEGIN
    SET p_ok = 0;
    SELECT jokers INTO p_jokers FROM player WHERE id = p_player_id;

    IF p_jokers > 0 THEN
        UPDATE player SET jokers = jokers - 1 WHERE id = p_player_id;
        SET p_jokers = p_jokers - 1;
        SET p_ok = 1;
    END IF;
END
