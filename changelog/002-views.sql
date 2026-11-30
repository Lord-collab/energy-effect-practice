--liquibase formatted sql

--changeset energy-effect:V2

CREATE OR REPLACE VIEW v_question_full AS
SELECT
    q.id                              AS question_id,
    q.question_text,
    q.explanation,
    q.question_type,
    q.numeric_answer,
    q.numeric_tolerance,
    q.source_ref,
    q.is_published,
    t.id                              AS topic_id,
    t.code                            AS topic_code,
    t.title                           AS topic_title,
    tc.id                             AS topic_category_id,
    tc.code                           AS topic_category_code,
    tc.title                          AS topic_category_title,
    d.id                              AS difficulty_id,
    d.level_no                        AS difficulty_no,
    d.title                           AS difficulty_title,
    d.base_points,
    d.time_limit_sec,
    (SELECT COUNT(*) FROM answer_option ao
      WHERE ao.question_id = q.id)                       AS option_count,
    (SELECT COUNT(*) FROM answer_option ao
      WHERE ao.question_id = q.id AND ao.is_correct = 1) AS correct_option_count,
    (SELECT GROUP_CONCAT(tg.code ORDER BY tg.code SEPARATOR ',')
       FROM question_tag qt
       JOIN tag tg ON tg.id = qt.tag_id
      WHERE qt.question_id = q.id)                       AS tag_codes
FROM question q
JOIN topic            t  ON t.id  = q.topic_id
JOIN topic_category   tc ON tc.id = t.topic_category_id
JOIN difficulty_level d  ON d.id  = q.difficulty_level_id;

CREATE OR REPLACE VIEW v_player_stats AS
SELECT
    p.id                                        AS player_id,
    p.username,
    p.display_name,
    p.xp,
    p.coins,
    p.level_no,
    p.created_at,
    p.last_seen_at,
    COALESCE(ans.total_answers, 0)              AS total_answers,
    COALESCE(ans.correct_answers, 0)            AS correct_answers,
    CASE WHEN COALESCE(ans.total_answers, 0) = 0 THEN 0
         ELSE ROUND(100.0 * ans.correct_answers / ans.total_answers, 2)
    END                                         AS accuracy_pct,
    COALESCE(ses.finished_sessions, 0)          AS finished_sessions,
    COALESCE(ans.correct_answers, 0)            AS best_score,
    COALESCE(kwh.kwh_saved, 0)                  AS kwh_saved,
    COALESCE(ach.achievements_unlocked, 0)      AS achievements_unlocked,
    COALESCE(qp.questions_in_review, 0)         AS questions_in_review,
    COALESCE(qpr.questions_in_progress, 0)      AS questions_in_progress,
    COALESCE(ans.avg_answers_ms, 0)             AS avg_response_ms
FROM player p
LEFT JOIN (
    SELECT
        gs.player_id,
        COUNT(*)                  AS total_answers,
        SUM(pa.is_correct)        AS correct_answers,
        ROUND(AVG(pa.response_ms)) AS avg_answers_ms
    FROM player_answer pa
    JOIN game_session  gs ON gs.id = pa.session_id
    GROUP BY gs.player_id
) ans ON ans.player_id = p.id
LEFT JOIN (
    SELECT gs.player_id,
           SUM(CASE WHEN gs.status = 'FINISHED' THEN 1 ELSE 0 END) AS finished_sessions
    FROM game_session gs
    GROUP BY gs.player_id
) ses ON ses.player_id = p.id
LEFT JOIN (
    SELECT gs.player_id, SUM(ss.saving_kwh) AS kwh_saved
    FROM simulation_step ss
    JOIN game_session gs ON gs.id = ss.session_id
    GROUP BY gs.player_id
) kwh ON kwh.player_id = p.id
LEFT JOIN (
    SELECT pa.player_id, COUNT(*) AS achievements_unlocked
    FROM player_achievement pa
    GROUP BY pa.player_id
) ach ON ach.player_id = p.id
LEFT JOIN (
    SELECT qp.player_id, COUNT(*) AS questions_in_progress
    FROM question_progress qp
    GROUP BY qp.player_id
) qpr ON qpr.player_id = p.id
LEFT JOIN (
    SELECT qp.player_id, COUNT(*) AS questions_in_review
    FROM question_progress qp
    WHERE qp.repetitions > 0
    GROUP BY qp.player_id
) qp ON qp.player_id = p.id;

CREATE OR REPLACE VIEW v_category_mastery AS
SELECT
    agg.player_id,
    agg.topic_category_id,
    agg.category_code,
    agg.category_title,
    agg.answers_total,
    agg.answers_correct,
    agg.mastery_pct,
    RANK() OVER (PARTITION BY agg.player_id ORDER BY agg.mastery_pct DESC, agg.category_title) AS category_rank,
    CASE
        WHEN agg.answers_total < 3      THEN 'недостаточно данных'
        WHEN agg.mastery_pct >= 90      THEN 'отлично'
        WHEN agg.mastery_pct >= 70      THEN 'хорошо'
        WHEN agg.mastery_pct >= 50      THEN 'средне'
        ELSE                                 'слабо'
    END AS mastery_grade
FROM (
    SELECT
        gs.player_id,
        tc.id                       AS topic_category_id,
        tc.code                     AS category_code,
        tc.title                    AS category_title,
        COUNT(*)                    AS answers_total,
        SUM(pa.is_correct)          AS answers_correct,
        ROUND(100.0 * SUM(pa.is_correct) / COUNT(*), 2) AS mastery_pct
    FROM player_answer pa
    JOIN game_session   gs ON gs.id = pa.session_id
    JOIN question       q  ON q.id  = pa.question_id
    JOIN topic          t  ON t.id  = q.topic_id
    JOIN topic_category tc ON tc.id = t.topic_category_id
    GROUP BY gs.player_id, tc.id, tc.code, tc.title
) agg;

CREATE OR REPLACE VIEW v_level_progress AS
SELECT
    gs.player_id,
    r.id                                     AS room_id,
    r.code                                   AS room_code,
    r.title                                  AS room_title,
    r.level_no,
    r.budget_rub,
    r.target_saving_pct,
    COUNT(DISTINCT gs.id)                    AS attempts,
    SUM(CASE WHEN gs.status = 'FINISHED' THEN 1 ELSE 0 END) AS finished_attempts,
    COALESCE(ROUND(MAX(st.saving_kwh), 3), 0) AS best_saving_kwh,
    COALESCE(ROUND(MAX(st.saving_rub), 2), 0) AS best_saving_rub,
    COALESCE(MAX(st.saving_pct), 0)           AS best_saving_pct,
    CASE
        WHEN MAX(st.saving_pct) IS NULL                              THEN 'не начато'
        WHEN MAX(st.saving_pct) >= r.target_saving_pct               THEN 'пройдено'
        ELSE                                                              'в процессе'
    END AS level_status
FROM game_session gs
JOIN room r ON r.id = gs.room_id
LEFT JOIN (
    SELECT
        ss.session_id,
        SUM(ss.saving_kwh) AS saving_kwh,
        SUM(ss.saving_rub) AS saving_rub,
        CASE
            WHEN MIN(ss.kwh_before) > 0
            THEN ROUND(100.0 * (MIN(ss.kwh_before) - MIN(ss.kwh_after)) / MIN(ss.kwh_before), 2)
            ELSE 0
        END AS saving_pct
    FROM simulation_step ss
    GROUP BY ss.session_id
) st ON st.session_id = gs.id
WHERE gs.mode = 'SIMULATION'
GROUP BY gs.player_id, r.id, r.code, r.title, r.level_no, r.budget_rub, r.target_saving_pct;

CREATE OR REPLACE VIEW v_due_for_review AS
SELECT
    qp.player_id,
    qp.question_id,
    qp.ease_factor,
    qp.interval_days,
    qp.repetitions,
    qp.wrong_count,
    qp.last_answered_at,
    qp.next_review_at,
    GREATEST(DATEDIFF(CURDATE(), DATE(qp.next_review_at)), 0) AS days_overdue,
    q.question_text,
    q.explanation,
    q.question_type,
    t.title                          AS topic_title,
    tc.title                         AS category_title,
    d.level_no                       AS difficulty_no,
    d.base_points
FROM question_progress qp
JOIN question         q  ON q.id  = qp.question_id
JOIN topic            t  ON t.id  = q.topic_id
JOIN topic_category   tc ON tc.id = t.topic_category_id
JOIN difficulty_level d  ON d.id  = q.difficulty_level_id
WHERE qp.next_review_at IS NOT NULL
  AND qp.next_review_at <= NOW()
  AND q.is_published = 1;

CREATE OR REPLACE VIEW v_room_energy AS
SELECT
    r.id                                     AS room_id,
    r.code                                   AS room_code,
    r.title                                  AS room_title,
    r.level_no,
    rt.id                                    AS room_type_id,
    rt.title                                 AS room_type_title,
    COUNT(ra.appliance_id)                   AS appliance_kinds,
    COALESCE(SUM(ra.quantity), 0)            AS appliance_total_qty,
    COALESCE(ROUND(SUM(
        ra.quantity * (
            a.power_watts * COALESCE(ra.hours_override, a.daily_hours)
          + a.standby_watts * (24 - COALESCE(ra.hours_override, a.daily_hours))
        ) / 1000.0
    ), 3), 0)                                AS kwh_per_day,
    COALESCE(ROUND(SUM(
        ra.quantity * (
            a.power_watts * COALESCE(ra.hours_override, a.daily_hours)
          + a.standby_watts * (24 - COALESCE(ra.hours_override, a.daily_hours))
        ) / 1000.0 * 365
    ), 2), 0)                                AS kwh_per_year
FROM room r
JOIN room_type rt ON rt.id = r.room_type_id
LEFT JOIN room_appliance ra ON ra.room_id = r.id AND ra.is_online = 1
LEFT JOIN appliance      a  ON a.id = ra.appliance_id
GROUP BY r.id, r.code, r.title, r.level_no, rt.id, rt.title;

CREATE OR REPLACE VIEW v_leaderboard AS
SELECT
    p.id                                   AS player_id,
    p.username,
    p.display_name,
    p.xp,
    p.coins,
    p.level_no,
    COALESCE(ans.correct_answers, 0)       AS correct_answers,
    COALESCE(ans.total_answers, 0)         AS total_answers,
    COALESCE(ses.finished_sessions, 0)     AS sessions_finished,
    COALESCE(kwh.kwh_saved, 0)             AS kwh_saved,
    RANK() OVER (ORDER BY p.xp DESC, p.coins DESC) AS rank_no
FROM player p
LEFT JOIN (
    SELECT gs.player_id,
           COUNT(*)              AS total_answers,
           SUM(pa.is_correct)    AS correct_answers,
           AVG(pa.response_ms)   AS avg_response_ms
    FROM player_answer pa
    JOIN game_session gs ON gs.id = pa.session_id
    GROUP BY gs.player_id
) ans ON ans.player_id = p.id
LEFT JOIN (
    SELECT gs.player_id,
           SUM(CASE WHEN gs.status = 'FINISHED' THEN 1 ELSE 0 END) AS finished_sessions
    FROM game_session gs
    GROUP BY gs.player_id
) ses ON ses.player_id = p.id
LEFT JOIN (
    SELECT gs.player_id, ROUND(SUM(ss.saving_kwh), 3) AS kwh_saved
    FROM simulation_step ss
    JOIN game_session gs ON gs.id = ss.session_id
    GROUP BY gs.player_id
) kwh ON kwh.player_id = p.id;
