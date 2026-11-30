--liquibase formatted sql

--changeset energy-effect:seed-12

DELETE FROM question_appliance;
DELETE FROM question_saving_action;

INSERT IGNORE INTO question_appliance (question_id, appliance_id)
SELECT q.id, a.id
  FROM question q
  JOIN appliance a
    ON CHAR_LENGTH(SUBSTRING_INDEX(a.title, ' ', 1)) >= 5
   AND LOWER(CONCAT(q.question_text, ' ', COALESCE(q.explanation, '')))
       LIKE CONCAT('%', LOWER(SUBSTRING_INDEX(a.title, ' ', 1)), '%');

INSERT IGNORE INTO question_appliance (question_id, appliance_id)
SELECT q.id, a.id
  FROM question q
  JOIN topic t           ON t.id = q.topic_id
  JOIN topic_category tc ON tc.id = t.topic_category_id
  JOIN appliance_category ac ON
       (tc.code = 'LIGHTING'   AND ac.code = 'LIGHTING')
    OR (tc.code = 'HEATING'    AND ac.code IN ('CLIMATE', 'VENTILATION'))
    OR (tc.code = 'WATER'      AND ac.code = 'WATER_HEATING')
    OR (tc.code = 'APPLIANCES' AND ac.code IN
        ('COLD', 'LAUNDRY', 'COOKING', 'ENTERTAINMENT', 'COMPUTING', 'OTHER'))
  JOIN appliance a ON a.category_id = ac.id
 WHERE NOT EXISTS (
       SELECT 1 FROM question_appliance qa WHERE qa.question_id = q.id
 );

INSERT IGNORE INTO question_saving_action (question_id, saving_action_id)
SELECT DISTINCT qa.question_id, asa.saving_action_id
  FROM question_appliance qa
  JOIN appliance_saving_action asa ON asa.appliance_id = qa.appliance_id;

SELECT
    (SELECT COUNT(*) FROM question)              AS questions,
    (SELECT COUNT(*) FROM question_appliance)    AS question_appliance,
    (SELECT COUNT(*) FROM question_saving_action) AS question_saving_action;
