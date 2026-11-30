--liquibase formatted sql

--changeset energy-effect:V4-1 splitStatements:false

DROP TRIGGER IF EXISTS trg_option_single_correct

--changeset energy-effect:V4-2 splitStatements:false
CREATE TRIGGER trg_option_single_correct
BEFORE INSERT ON answer_option
FOR EACH ROW
BEGIN
    DECLARE v_qtype    VARCHAR(20);
    DECLARE v_existing INT DEFAULT 0;

    IF NEW.is_correct = 1 THEN
        SELECT question_type INTO v_qtype
          FROM question
         WHERE id = NEW.question_id;

        IF v_qtype IN ('ONE_CHOICE', 'TRUE_FALSE') THEN
            SELECT COUNT(*) INTO v_existing
              FROM answer_option
             WHERE question_id = NEW.question_id
               AND is_correct = 1;

            IF v_existing > 0 THEN
                SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT =
                        'У вопроса типа ONE_CHOICE/TRUE_FALSE уже есть верный вариант';
            END IF;
        END IF;
    END IF;
END

--changeset energy-effect:V4-3 splitStatements:false

DROP TRIGGER IF EXISTS trg_option_guard_last_correct

--changeset energy-effect:V4-4 splitStatements:false
CREATE TRIGGER trg_option_guard_last_correct
BEFORE DELETE ON answer_option
FOR EACH ROW
BEGIN
    DECLARE v_remaining INT DEFAULT 0;

    IF OLD.is_correct = 1 THEN
        SELECT COUNT(*) INTO v_remaining
          FROM answer_option
         WHERE question_id = OLD.question_id
           AND is_correct = 1;

        IF v_remaining <= 1 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Нельзя удалить единственный верный вариант ответа';
        END IF;
    END IF;
END

--changeset energy-effect:V4-5 splitStatements:false

DROP TRIGGER IF EXISTS trg_question_audit_ins

--changeset energy-effect:V4-6 splitStatements:false
CREATE TRIGGER trg_question_audit_ins
AFTER INSERT ON question
FOR EACH ROW
BEGIN
    INSERT INTO question_audit (question_id, operation, changed_by, new_row)
    VALUES (
        NEW.id,
        'INSERT',
        COALESCE(@app_user, USER()),
        JSON_OBJECT(
            'id',                  NEW.id,
            'topic_id',            NEW.topic_id,
            'difficulty_level_id', NEW.difficulty_level_id,
            'question_type',       NEW.question_type,
            'question_text',       NEW.question_text,
            'is_published',        NEW.is_published
        )
    );
END

--changeset energy-effect:V4-7 splitStatements:false

DROP TRIGGER IF EXISTS trg_question_audit_upd

--changeset energy-effect:V4-8 splitStatements:false
CREATE TRIGGER trg_question_audit_upd
AFTER UPDATE ON question
FOR EACH ROW
BEGIN
    INSERT INTO question_audit (question_id, operation, changed_by, old_row, new_row)
    VALUES (
        NEW.id,
        'UPDATE',
        COALESCE(@app_user, USER()),
        JSON_OBJECT(
            'id',                  OLD.id,
            'topic_id',            OLD.topic_id,
            'difficulty_level_id', OLD.difficulty_level_id,
            'question_type',       OLD.question_type,
            'question_text',       OLD.question_text,
            'is_published',        OLD.is_published
        ),
        JSON_OBJECT(
            'id',                  NEW.id,
            'topic_id',            NEW.topic_id,
            'difficulty_level_id', NEW.difficulty_level_id,
            'question_type',       NEW.question_type,
            'question_text',       NEW.question_text,
            'is_published',        NEW.is_published
        )
    );
END

--changeset energy-effect:V4-9 splitStatements:false

DROP TRIGGER IF EXISTS trg_question_audit_del

--changeset energy-effect:V4-10 splitStatements:false
CREATE TRIGGER trg_question_audit_del
AFTER DELETE ON question
FOR EACH ROW
BEGIN
    INSERT INTO question_audit (question_id, operation, changed_by, old_row)
    VALUES (
        OLD.id,
        'DELETE',
        COALESCE(@app_user, USER()),
        JSON_OBJECT(
            'id',                  OLD.id,
            'topic_id',            OLD.topic_id,
            'difficulty_level_id', OLD.difficulty_level_id,
            'question_type',       OLD.question_type,
            'question_text',       OLD.question_text,
            'is_published',        OLD.is_published
        )
    );
END

--changeset energy-effect:V4-11 splitStatements:false

DROP TRIGGER IF EXISTS trg_player_level_sync

--changeset energy-effect:V4-12 splitStatements:false
CREATE TRIGGER trg_player_level_sync
BEFORE UPDATE ON player
FOR EACH ROW
BEGIN
    IF NEW.xp <> OLD.xp THEN
        SET NEW.level_no = fn_player_level(NEW.xp);
    END IF;
END

--changeset energy-effect:V4-13 splitStatements:false

DROP TRIGGER IF EXISTS trg_session_stats

--changeset energy-effect:V4-14 splitStatements:false
CREATE TRIGGER trg_session_stats
AFTER INSERT ON player_answer
FOR EACH ROW
BEGIN
    UPDATE game_session
       SET correct_count = correct_count + IF(NEW.is_correct = 1, 1, 0),
           wrong_count   = wrong_count   + IF(NEW.is_correct = 0, 1, 0)
     WHERE id = NEW.session_id;
END

--changeset energy-effect:V4-15 splitStatements:false

DROP TRIGGER IF EXISTS trg_progress_defaults

--changeset energy-effect:V4-16 splitStatements:false
CREATE TRIGGER trg_progress_defaults
BEFORE INSERT ON question_progress
FOR EACH ROW
BEGIN
    IF NEW.next_review_at IS NULL THEN
        SET NEW.next_review_at = DATE_ADD(NOW(), INTERVAL NEW.interval_days DAY);
    END IF;

    IF NEW.ease_factor < 1.30 THEN
        SET NEW.ease_factor = 1.30;
    ELSEIF NEW.ease_factor > 3.50 THEN
        SET NEW.ease_factor = 3.50;
    END IF;
END
