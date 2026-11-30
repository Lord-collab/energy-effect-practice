--liquibase formatted sql

--changeset energy-effect:V11

SET NAMES utf8mb4;

UPDATE question
   SET question_text = 'Дневной тариф 0,2581 Br/кВт·ч, ночной 0,18 Br/кВт·ч. Из 200 кВт·ч в месяц 100 приходится на ночь. Сколько Br сэкономлено против чисто дневного тарифа? Ответ округли до целого.',
       explanation = 'Чисто дневной: 200 × 0,2581 = 51,6 Br. Двухтарифный: 100 × 0,2581 + 100 × 0,18 = 43,8 Br. Экономия ≈ 8 Br.',
       numeric_answer = 8.0000,
       numeric_tolerance = 2.0000
 WHERE id = 99;

UPDATE question
   SET question_text = 'Лампа мощностью 100 Вт горит 10 часов в сутки. Тариф 0,2581 Br/кВт·ч. Сколько Br она съест за 30 дней? Ответ округли до целого.',
       explanation = '0,1 кВт × 10 ч × 30 дней = 30 кВт·ч. 30 × 0,2581 = 7,7 ≈ 8 Br.',
       numeric_answer = 8.0000,
       numeric_tolerance = 2.0000
 WHERE id = 127;

UPDATE question
   SET question_text = 'Холодильник потребляет 1 кВт·ч в сутки. Тариф 0,2581 Br/кВт·ч. Сколько Br уйдёт на него за год (365 дней)? Ответ округли до целого.',
       explanation = '1 × 365 = 365 кВт·ч. 365 × 0,2581 = 94,2 ≈ 94 Br.',
       numeric_answer = 94.0000,
       numeric_tolerance = 5.0000
 WHERE id = 129;

UPDATE question
   SET question_text = 'Прибор мощностью 0,5 кВт работает 8 часов в сутки. Тариф 0,2581 Br/кВт·ч. Сколько Br уйдёт за 30 дней? Ответ округли до целого.',
       explanation = '0,5 × 8 = 4 кВт·ч в сутки. За 30 дней 120 кВт·ч. 120 × 0,2581 = 31 Br.',
       numeric_answer = 31.0000,
       numeric_tolerance = 3.0000
 WHERE id = 170;

UPDATE question
   SET explanation = 'Затраты делят на годовую экономию в Br. Результат — число лет до возврата вложений.'
 WHERE id = 179;
