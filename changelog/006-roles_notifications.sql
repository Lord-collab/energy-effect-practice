--liquibase formatted sql

--changeset energy-effect:V6-1 splitStatements:false

SET NAMES utf8mb4

--changeset energy-effect:V6-2 splitStatements:false
SET time_zone = '+03:00'

--changeset energy-effect:V6-3 splitStatements:false

CREATE TABLE role (
    id          TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
    code        VARCHAR(16)      NOT NULL COMMENT 'Машинный код роли: PLAYER / TEACHER / ADMIN',
    title       VARCHAR(64)      NOT NULL COMMENT 'Название роли для интерфейса',
    description VARCHAR(255)     NOT NULL DEFAULT '' COMMENT 'Описание прав',
    PRIMARY KEY (id),
    UNIQUE KEY uq_role_code (code)
) ENGINE = InnoDB COMMENT = 'Справочник ролей пользователей'

--changeset energy-effect:V6-4 splitStatements:false

INSERT INTO role (id, code, title, description) VALUES
    (1, 'PLAYER',   'Игрок',           'Проходит викторину и симулятор, следит за прогрессом и достижениями'),
    (2, 'TEACHER',  'Преподаватель',  'Управляет игровым контентом, видит аналитику по обучающимся'),
    (3, 'ADMIN',    'Администратор',  'Полный доступ к справочникам, импорту и экспорту данных')

--changeset energy-effect:V6-5 splitStatements:false

ALTER TABLE player
    ADD COLUMN role_id TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT 'Роль: 1=PLAYER, 2=TEACHER, 3=ADMIN' AFTER is_guest,
    ADD CONSTRAINT fk_player_role FOREIGN KEY (role_id) REFERENCES role (id),
    ADD KEY idx_player_role (role_id)

--changeset energy-effect:V6-6 splitStatements:false

CREATE TABLE notification (
    id         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    player_id  BIGINT UNSIGNED NOT NULL,
    kind       ENUM('LEVEL_UP','ACHIEVEMENT','REVIEW_DUE','SYSTEM') NOT NULL DEFAULT 'SYSTEM',
    title      VARCHAR(128)    NOT NULL COMMENT 'Заголовок уведомления',
    body       VARCHAR(512)    NOT NULL DEFAULT '' COMMENT 'Текст уведомления',
    related_id BIGINT UNSIGNED     NULL COMMENT 'Объект, на который ведёт уведомление',
    is_read    TINYINT(1)      NOT NULL DEFAULT 0,
    created_at DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    read_at    DATETIME            NULL,
    PRIMARY KEY (id),
    KEY idx_notification_player_read (player_id, is_read),
    KEY idx_notification_player_time (player_id, created_at DESC),
    CONSTRAINT fk_notification_player FOREIGN KEY (player_id) REFERENCES player (id) ON DELETE CASCADE
) ENGINE = InnoDB COMMENT = 'Уведомления игрока (уровень, достижение, повторение)'

--changeset energy-effect:V6-7 splitStatements:false

CREATE OR REPLACE VIEW v_unread_notifications AS
SELECT
    n.id,
    n.player_id,
    n.kind,
    n.title,
    n.body,
    n.related_id,
    n.created_at,
    DATEDIFF(CURDATE(), DATE(n.created_at)) AS age_days
FROM notification n
WHERE n.is_read = 0

--changeset energy-effect:V6-8 splitStatements:false

CREATE OR REPLACE VIEW v_teacher_overview AS
WITH topic_mastery AS (
    SELECT
        gs.player_id,
        t.id                AS topic_id,
        t.title             AS topic_title,
        tc.id               AS topic_category_id,
        COUNT(*)           AS answers_total,
        SUM(pa.is_correct) AS answers_correct,
        ROUND(100.0 * SUM(pa.is_correct) / COUNT(*), 2) AS mastery_pct
    FROM player_answer pa
    JOIN game_session   gs ON gs.id = pa.session_id
    JOIN question       q  ON q.id  = pa.question_id
    JOIN topic          t  ON t.id  = q.topic_id
    JOIN topic_category tc ON tc.id = t.topic_category_id
    GROUP BY gs.player_id, t.id, t.title, tc.id
),
weakest_category AS (
    SELECT player_id, topic_category_id, category_title, mastery_pct
    FROM (
        SELECT cm.player_id,
               cm.topic_category_id,
               cm.category_title,
               cm.mastery_pct,
               ROW_NUMBER() OVER (
                   PARTITION BY cm.player_id
                   ORDER BY cm.mastery_pct ASC, cm.category_title
               ) AS rn
        FROM v_category_mastery cm
    ) ranked
    WHERE ranked.rn = 1
),
worst_topic AS (
    SELECT r.player_id, r.topic_title
    FROM (
        SELECT tm.player_id,
               tm.topic_category_id,
               tm.topic_title,
               ROW_NUMBER() OVER (
                   PARTITION BY tm.player_id, tm.topic_category_id
                   ORDER BY tm.mastery_pct ASC, tm.topic_title
               ) AS rn
        FROM topic_mastery tm
    ) r
    JOIN weakest_category wc
      ON wc.player_id = r.player_id
     AND wc.topic_category_id = r.topic_category_id
    WHERE r.rn = 1
),
activity AS (
    SELECT gs.player_id,
           MAX(pa.answered_at) AS last_activity,
           COUNT(DISTINCT DATE(pa.answered_at)) AS active_days
    FROM player_answer pa
    JOIN game_session gs ON gs.id = pa.session_id
    GROUP BY gs.player_id
)
SELECT
    p.id                              AS player_id,
    p.username,
    p.display_name,
    r.code                            AS role_code,
    p.level_no,
    p.xp,
    p.coins,
    p.created_at                      AS registered_at,
    COALESCE(ps.total_answers, 0)     AS total_answers,
    COALESCE(ps.correct_answers, 0)   AS correct_answers,
    COALESCE(ps.accuracy_pct, 0)      AS accuracy_pct,
    COALESCE(ps.finished_sessions, 0) AS finished_sessions,
    COALESCE(ps.questions_in_review, 0) AS questions_in_review,
    COALESCE(ps.achievements_unlocked, 0) AS achievements_unlocked,
    COALESCE(ps.kwh_saved, 0)         AS kwh_saved,
    COALESCE(ps.avg_response_ms, 0)   AS avg_response_ms,
    COALESCE(act.active_days, 0)      AS active_days,
    act.last_activity,
    wc.category_title                 AS weakest_category,
    wc.mastery_pct                    AS weakest_category_pct,
    COALESCE(
        wt.topic_title,
        (SELECT t2.title FROM topic t2
          WHERE t2.topic_category_id = wc.topic_category_id
          ORDER BY t2.title LIMIT 1)
    )                                 AS recommended_topic
FROM player p
JOIN role r ON r.id = p.role_id
LEFT JOIN v_player_stats      ps  ON ps.player_id  = p.id
LEFT JOIN weakest_category    wc  ON wc.player_id  = p.id
LEFT JOIN worst_topic         wt  ON wt.player_id  = p.id
LEFT JOIN activity            act ON act.player_id = p.id
WHERE r.code = 'PLAYER'

--changeset energy-effect:V6-9 splitStatements:false

DROP TRIGGER IF EXISTS trg_player_level_notify

--changeset energy-effect:V6-10 splitStatements:false
CREATE TRIGGER trg_player_level_notify
AFTER UPDATE ON player
FOR EACH ROW
BEGIN
    IF NEW.level_no > OLD.level_no THEN
        INSERT INTO notification (player_id, kind, title, body, related_id)
        VALUES (
            NEW.id,
            'LEVEL_UP',
            CONCAT('Новый уровень: ', NEW.level_no),
            CONCAT('Поздравляем! Вы достигли ', NEW.level_no,
                   ' уровня. Всего накоплено ', NEW.xp, ' XP.'),
            NEW.level_no
        );
    END IF;
END

--changeset energy-effect:V6-11 splitStatements:false

DROP TRIGGER IF EXISTS trg_achievement_notify

--changeset energy-effect:V6-12 splitStatements:false
CREATE TRIGGER trg_achievement_notify
AFTER INSERT ON player_achievement
FOR EACH ROW
BEGIN
    DECLARE v_title VARCHAR(96);
    DECLARE v_desc  VARCHAR(512);

    SELECT title, description INTO v_title, v_desc
      FROM achievement
     WHERE id = NEW.achievement_id;

    INSERT INTO notification (player_id, kind, title, body, related_id)
    VALUES (
        NEW.player_id,
        'ACHIEVEMENT',
        CONCAT('Достижение открыто: ', COALESCE(v_title, 'Новое достижение')),
        COALESCE(v_desc, ''),
        NEW.achievement_id
    );
END
