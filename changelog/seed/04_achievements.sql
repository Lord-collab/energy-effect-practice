--liquibase formatted sql

--changeset energy-effect:seed-04

SET NAMES utf8mb4;

INSERT INTO achievement (id, code, title, description, icon, criterion, threshold, reward_coins, reward_xp, sort_order) VALUES
(1,  'FIRST_STEPS',      'Первые шаги',            'Ответить верно на первый вопрос',                      'star',    'TOTAL_CORRECT',     1,     5,    10,  1),
(2,  'TEN_CORRECT',      'Десятка',                'Дать 10 верных ответов',                               'medal',   'TOTAL_CORRECT',    10,    20,    50,  2),
(3,  'HUNDRED_CORRECT',  'Сотня',                  'Дать 100 верных ответов',                              'trophy',  'TOTAL_CORRECT',   100,   150,   500,  3),
(4,  'STREAK_5',         'На волне',               'Ответить верно 5 раз подряд на один вопрос',           'flame',   'STREAK',            5,    30,    80,  4),
(5,  'STREAK_15',        'Несбиваемый',            'Ответить верно 15 раз подряд на один вопрос',          'flame',   'STREAK',           15,   100,   300,  5),
(6,  'FIRST_SESSION',    'Сессия закрыта',         'Завершить первую викторину',                           'check',   'SESSIONS_FINISHED', 1,    10,    20,  6),
(7,  'TEN_SESSIONS',     'Постоянный игрок',       'Завершить 10 викторин',                                'check',   'SESSIONS_FINISHED',10,    70,   200,  7),
(8,  'KWH_100',          'Первая сотня кВт·ч',     'Сэкономить 100 кВт·ч в симуляторе',                    'bolt',    'KWH_SAVED',       100,    80,   250,  8),
(9,  'KWH_1000',         'Киловатт-часов много не бывает', 'Сэкономить 1000 кВт·ч в симуляторе',           'bolt',    'KWH_SAVED',      1000,   400,  1200,  9),
(10, 'RICH_500',         'Энергосберегающий кошелёк', 'Накопить 500 монет',                                'coin',    'COINS_EARNED',    500,     0,   300, 10),
(11, 'MASTER_LIGHTING',  'Мастер освещения',       'Достичь 90 % освоения категории «Освещение»',          'lightbulb','TOPIC_MASTERY',  90,   120,   400, 11),
(12, 'PERFECT_QUIZ',     'Без единой ошибки',      'Завершить сессию без ошибок (минимум 5 вопросов)',     'crown',   'PERFECT_SESSION',  1,   100,   350, 12);

SELECT '04_achievements.sql — загружено' AS status,
       (SELECT COUNT(*) FROM achievement) AS achievements;
