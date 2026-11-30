--liquibase formatted sql

--changeset energy-effect:V10

SET NAMES utf8mb4;

UPDATE room
   SET budget_rub = ROUND(budget_rub * 0.0335, 2);

UPDATE saving_action
   SET cost_rub = ROUND(cost_rub * 0.0335, 2);

UPDATE appliance
   SET price_rub = ROUND(price_rub * 0.0335, 2)
 WHERE price_rub IS NOT NULL;

UPDATE saving_action sa
   JOIN (
       SELECT saving_action_id,
              AVG(gain_kwh_per_year) AS avg_gain
         FROM appliance_saving_action
        WHERE gain_kwh_per_year > 0
        GROUP BY saving_action_id
   ) g ON g.saving_action_id = sa.id
   SET sa.payback_note = CASE
       WHEN sa.cost_rub = 0 THEN
           CONCAT('Затрат не требует — экономия ', ROUND(g.avg_gain, 1), ' кВт·ч/год сразу')
       WHEN ROUND(sa.cost_rub / GREATEST(g.avg_gain * 0.2581 / 12, 0.01)) > 120 THEN
           CONCAT('Окупается дольше 10 лет при тарифе 0,2581 Br/кВт·ч (средняя экономия ',
                  ROUND(g.avg_gain, 1), ' кВт·ч/год)')
       ELSE
           CONCAT('Окупается примерно за ',
                  ROUND(sa.cost_rub / GREATEST(g.avg_gain * 0.2581 / 12, 0.01)),
                  ' мес. при тарифе 0,2581 Br/кВт·ч (средняя экономия ',
                  ROUND(g.avg_gain, 1),
                  ' кВт·ч/год)')
   END;
