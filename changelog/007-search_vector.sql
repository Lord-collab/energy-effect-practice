--liquibase formatted sql

--changeset energy-effect:V7-1 splitStatements:false

SET NAMES utf8mb4

--changeset energy-effect:V7-2 splitStatements:false
SET time_zone = '+03:00'

--changeset energy-effect:V7-3 splitStatements:false

ALTER TABLE question
    ADD COLUMN search_vector VARCHAR(2048) NULL
        COMMENT 'Поисковый текст: вопрос + разбор + тема + категория' AFTER explanation,
    ADD FULLTEXT KEY ft_question_search_vector (search_vector)

--changeset energy-effect:V7-4 splitStatements:false

DROP FUNCTION IF EXISTS fn_search_vector

--changeset energy-effect:V7-5 splitStatements:false
CREATE FUNCTION fn_search_vector(
    p_question_id INT UNSIGNED,
    p_text        VARCHAR(1024),
    p_explanation VARCHAR(1024),
    p_topic_id    SMALLINT UNSIGNED
)
RETURNS VARCHAR(2048)
READS SQL DATA
COMMENT 'Поисковый текст вопроса: текст + разбор + тема + категория'
BEGIN
    DECLARE v_topic    VARCHAR(96);
    DECLARE v_category VARCHAR(64);
    DECLARE v_result   VARCHAR(2048);

    SELECT t.title, tc.title INTO v_topic, v_category
      FROM topic t
      JOIN topic_category tc ON tc.id = t.topic_category_id
     WHERE t.id = p_topic_id;

    SET v_result = CONCAT_WS(' ',
        COALESCE(p_text, ''),
        COALESCE(p_explanation, ''),
        COALESCE(v_topic, ''),
        COALESCE(v_category, ''));

    RETURN LEFT(COALESCE(v_result, ''), 2048);
END

--changeset energy-effect:V7-6 splitStatements:false

DROP TRIGGER IF EXISTS trg_question_search_vector_ins

--changeset energy-effect:V7-7 splitStatements:false
CREATE TRIGGER trg_question_search_vector_ins
BEFORE INSERT ON question
FOR EACH ROW
BEGIN
    SET NEW.search_vector = fn_search_vector(
        NEW.id, NEW.question_text, NEW.explanation, NEW.topic_id
    );
END

--changeset energy-effect:V7-8 splitStatements:false

DROP TRIGGER IF EXISTS trg_question_search_vector_upd

--changeset energy-effect:V7-9 splitStatements:false
CREATE TRIGGER trg_question_search_vector_upd
BEFORE UPDATE ON question
FOR EACH ROW
BEGIN
    IF NOT (NEW.question_text <=> OLD.question_text
        AND NEW.explanation  <=> OLD.explanation
        AND NEW.topic_id     <=> OLD.topic_id) THEN

        SET NEW.search_vector = fn_search_vector(
            NEW.id, NEW.question_text, NEW.explanation, NEW.topic_id
        );
    END IF;
END

--changeset energy-effect:V7-10 splitStatements:false

UPDATE question q
   SET q.search_vector = fn_search_vector(
           q.id, q.question_text, q.explanation, q.topic_id
       )
 WHERE q.search_vector IS NULL
    OR q.search_vector <> fn_search_vector(
           q.id, q.question_text, q.explanation, q.topic_id
       )
