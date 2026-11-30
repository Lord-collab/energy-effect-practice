--liquibase formatted sql

--changeset energy-effect:V1

SET NAMES utf8mb4;
SET time_zone = '+03:00';

CREATE TABLE energy_class (
    id          SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    code        VARCHAR(8)        NOT NULL COMMENT 'A++, A+, A, B, C, D, E, F, G',
    ordinal     SMALLINT          NOT NULL COMMENT 'Порядковый номер для сортировки: чем меньше, тем эффективнее',
    ref_ratio   DECIMAL(5,3)      NOT NULL COMMENT 'Отношение потребления к эталонному (1.000 = эталон)',
    title       VARCHAR(64)       NOT NULL,
    description VARCHAR(512)          NULL,
    color_hex   CHAR(7)               NULL COMMENT '#RRGGBB для отрисовки в UI',
    PRIMARY KEY (id),
    UNIQUE KEY uq_energy_class_code (code),
    UNIQUE KEY uq_energy_class_ordinal (ordinal),
    CONSTRAINT chk_energy_class_ratio CHECK (ref_ratio > 0),
    CONSTRAINT chk_energy_class_color CHECK (color_hex IS NULL OR color_hex REGEXP '^#[0-9A-Fa-f]{6}$')
) ENGINE = InnoDB COMMENT = 'Классы энергоэффективности A++..G';

CREATE TABLE room_type (
    id         SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    code       VARCHAR(32)       NOT NULL,
    title      VARCHAR(64)       NOT NULL,
    icon       VARCHAR(64)           NULL,
    sort_order SMALLINT          NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_room_type_code (code)
) ENGINE = InnoDB COMMENT = 'Типы помещений: кухня, спальня, ванная, ...';

CREATE TABLE appliance_category (
    id         SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    code       VARCHAR(32)       NOT NULL,
    title      VARCHAR(64)       NOT NULL,
    icon       VARCHAR(64)           NULL,
    sort_order SMALLINT          NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_appliance_category_code (code)
) ENGINE = InnoDB COMMENT = 'Категории приборов: холодильник, освещение, климат, ...';

CREATE TABLE appliance (
    id              INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    category_id     SMALLINT UNSIGNED NOT NULL,
    energy_class_id SMALLINT UNSIGNED     NULL,
    code            VARCHAR(48)       NOT NULL,
    title           VARCHAR(96)       NOT NULL,
    power_watts     DECIMAL(8,2)      NOT NULL COMMENT 'Потребляемая мощность, Вт',
    daily_hours     DECIMAL(4,2)      NOT NULL COMMENT 'Среднесуточная работа, ч',
    standby_watts   DECIMAL(6,2)      NOT NULL DEFAULT 0 COMMENT 'Потребление в режиме ожидания, Вт',
    price_rub       DECIMAL(10,2)         NULL COMMENT 'Ориентировочная стоимость, ₽',
    lifespan_years  TINYINT UNSIGNED      NULL COMMENT 'Срок службы, лет',
    description     VARCHAR(512)          NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_appliance_code (code),
    KEY idx_appliance_category (category_id),
    KEY idx_appliance_energy_class (energy_class_id),
    CONSTRAINT fk_appliance_category     FOREIGN KEY (category_id)     REFERENCES appliance_category (id),
    CONSTRAINT fk_appliance_energy_class FOREIGN KEY (energy_class_id) REFERENCES energy_class (id),
    CONSTRAINT chk_appliance_power  CHECK (power_watts > 0),
    CONSTRAINT chk_appliance_hours  CHECK (daily_hours >= 0 AND daily_hours <= 24),
    CONSTRAINT chk_appliance_standby CHECK (standby_watts >= 0)
) ENGINE = InnoDB COMMENT = 'Реестр приборов с мощностью и режимом работы';

CREATE TABLE saving_action (
    id           INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    code         VARCHAR(48)       NOT NULL,
    action_kind  ENUM('REPLACE','DISABLE','REGULATE','BEHAVIOR') NOT NULL,
    title        VARCHAR(96)       NOT NULL,
    description  VARCHAR(512)          NULL,
    comfort_cost TINYINT UNSIGNED  NOT NULL DEFAULT 0 COMMENT '0 = без потери комфорта, 3 = заметно',
    cost_rub     DECIMAL(10,2)     NOT NULL DEFAULT 0 COMMENT 'Затраты на внедрение, ₽',
    payback_note VARCHAR(255)          NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_saving_action_code (code),
    KEY idx_saving_action_kind (action_kind),
    CONSTRAINT chk_saving_action_comfort CHECK (comfort_cost <= 3),
    CONSTRAINT chk_saving_action_cost    CHECK (cost_rub >= 0)
) ENGINE = InnoDB COMMENT = 'Меры энергосбережения: замена, отключение, регулировка, поведение';

CREATE TABLE appliance_saving_action (
    appliance_id      INT UNSIGNED      NOT NULL,
    saving_action_id  INT UNSIGNED      NOT NULL,
    gain_kwh_per_year DECIMAL(10,2)     NOT NULL COMMENT 'Экономия, кВт·ч в год',
    PRIMARY KEY (appliance_id, saving_action_id),
    KEY idx_asa_action (saving_action_id),
    CONSTRAINT fk_asa_appliance FOREIGN KEY (appliance_id)     REFERENCES appliance (id)      ON DELETE CASCADE,
    CONSTRAINT fk_asa_action    FOREIGN KEY (saving_action_id) REFERENCES saving_action (id)  ON DELETE CASCADE,
    CONSTRAINT chk_asa_gain CHECK (gain_kwh_per_year >= 0)
) ENGINE = InnoDB COMMENT = 'M:N: применимость мер к приборам и эффект';

CREATE TABLE topic_category (
    id         SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    code       VARCHAR(32)       NOT NULL,
    title      VARCHAR(64)       NOT NULL,
    icon       VARCHAR(64)           NULL,
    sort_order SMALLINT          NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_topic_category_code (code)
) ENGINE = InnoDB COMMENT = 'Категории викторины: бытовая техника, освещение, утепление, ...';

CREATE TABLE topic (
    id                SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    topic_category_id SMALLINT UNSIGNED NOT NULL,
    code              VARCHAR(48)       NOT NULL,
    title             VARCHAR(96)       NOT NULL,
    summary           VARCHAR(512)          NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_topic_code (code),
    KEY idx_topic_category (topic_category_id),
    CONSTRAINT fk_topic_category FOREIGN KEY (topic_category_id) REFERENCES topic_category (id)
) ENGINE = InnoDB COMMENT = 'Темы внутри категорий';

CREATE TABLE difficulty_level (
    id             TINYINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    level_no       TINYINT UNSIGNED  NOT NULL COMMENT '1..5',
    title          VARCHAR(32)       NOT NULL,
    base_points    SMALLINT UNSIGNED NOT NULL COMMENT 'Базовые очки за верный ответ',
    time_limit_sec SMALLINT UNSIGNED NOT NULL DEFAULT 30,
    PRIMARY KEY (id),
    UNIQUE KEY uq_difficulty_level_no (level_no),
    CONSTRAINT chk_difficulty_no     CHECK (level_no BETWEEN 1 AND 5),
    CONSTRAINT chk_difficulty_points CHECK (base_points > 0),
    CONSTRAINT chk_difficulty_time   CHECK (time_limit_sec BETWEEN 5 AND 300)
) ENGINE = InnoDB COMMENT = 'Уровни сложности 1..5 с базовыми очками';

CREATE TABLE question (
    id                  INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    topic_id            SMALLINT UNSIGNED NOT NULL,
    difficulty_level_id TINYINT UNSIGNED  NOT NULL,
    question_type       ENUM('ONE_CHOICE','MULTI_CHOICE','TRUE_FALSE','NUMERIC') NOT NULL,
    question_text       VARCHAR(1024)     NOT NULL,
    explanation         VARCHAR(1024)         NULL COMMENT 'Разбор ответа, показывается после',
    source_ref          VARCHAR(255)          NULL COMMENT 'Источник факта: ФЗ-261, ГОСТ, ...',
    numeric_answer      DECIMAL(12,4)         NULL COMMENT 'Эталон для question_type = NUMERIC',
    numeric_tolerance   DECIMAL(12,4)         NULL COMMENT 'Допуск для NUMERIC',
    is_published        TINYINT(1)        NOT NULL DEFAULT 1,
    created_at          DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at          DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_question_topic_diff (topic_id, difficulty_level_id),
    KEY idx_question_type (question_type),
    KEY idx_question_published (is_published),
    CONSTRAINT fk_question_topic      FOREIGN KEY (topic_id)            REFERENCES topic (id),
    CONSTRAINT fk_question_difficulty FOREIGN KEY (difficulty_level_id) REFERENCES difficulty_level (id),
    CONSTRAINT chk_question_numeric CHECK (
        (question_type = 'NUMERIC'  AND numeric_answer IS NOT NULL)
        OR (question_type <> 'NUMERIC' AND numeric_answer IS NULL)
    ),
    FULLTEXT KEY ft_question_search (question_text, explanation)
) ENGINE = InnoDB COMMENT = 'Вопросы викторины, 4 типа';

CREATE TABLE answer_option (
    id          INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    question_id INT UNSIGNED      NOT NULL,
    position    TINYINT UNSIGNED  NOT NULL COMMENT 'Порядок вывода 1..8',
    option_text VARCHAR(512)      NOT NULL,
    is_correct  TINYINT(1)        NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_answer_option_pos (question_id, position),
    KEY idx_answer_option_question (question_id),
    KEY idx_answer_option_correct (question_id, is_correct),
    CONSTRAINT fk_answer_option_question FOREIGN KEY (question_id) REFERENCES question (id) ON DELETE CASCADE,
    CONSTRAINT chk_answer_option_pos CHECK (position BETWEEN 1 AND 8)
) ENGINE = InnoDB COMMENT = 'Варианты ответов на вопросы';

CREATE TABLE tag (
    id    SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    code  VARCHAR(32)       NOT NULL,
    title VARCHAR(64)       NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_tag_code (code)
) ENGINE = InnoDB COMMENT = 'Теги для гибкой выборки вопросов';

CREATE TABLE question_tag (
    question_id INT UNSIGNED      NOT NULL,
    tag_id      SMALLINT UNSIGNED NOT NULL,
    PRIMARY KEY (question_id, tag_id),
    KEY idx_question_tag_tag (tag_id),
    CONSTRAINT fk_question_tag_question FOREIGN KEY (question_id) REFERENCES question (id) ON DELETE CASCADE,
    CONSTRAINT fk_question_tag_tag      FOREIGN KEY (tag_id)      REFERENCES tag (id)      ON DELETE CASCADE
) ENGINE = InnoDB COMMENT = 'M:N: вопросы ↔ теги';

CREATE TABLE room (
    id                INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    room_type_id      SMALLINT UNSIGNED NOT NULL,
    code              VARCHAR(48)       NOT NULL,
    title             VARCHAR(96)       NOT NULL,
    description       VARCHAR(512)          NULL,
    level_no          TINYINT UNSIGNED  NOT NULL COMMENT 'Номер уровня комнаты 1..9 (запас 1..99)',
    budget_rub        DECIMAL(10,2)     NOT NULL DEFAULT 0 COMMENT 'Бюджет на улучшения, ₽',
    target_saving_pct DECIMAL(5,2)      NOT NULL DEFAULT 0 COMMENT 'Целевая экономия, %',
    sort_order        SMALLINT          NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_room_code (code),
    UNIQUE KEY uq_room_level (level_no),
    KEY idx_room_type (room_type_id),
    CONSTRAINT fk_room_type FOREIGN KEY (room_type_id) REFERENCES room_type (id),
    CONSTRAINT chk_room_level   CHECK (level_no BETWEEN 1 AND 99),
    CONSTRAINT chk_room_budget  CHECK (budget_rub >= 0),
    CONSTRAINT chk_room_saving  CHECK (target_saving_pct BETWEEN 0 AND 100)
) ENGINE = InnoDB COMMENT = 'Комнаты-уровни симулятора дома';

CREATE TABLE room_appliance (
    room_id        INT UNSIGNED      NOT NULL,
    appliance_id   INT UNSIGNED      NOT NULL,
    quantity       TINYINT UNSIGNED  NOT NULL DEFAULT 1,
    is_online      TINYINT(1)        NOT NULL DEFAULT 1 COMMENT 'Участвует ли в расчёте',
    hours_override DECIMAL(4,2)          NULL COMMENT 'Переопределение часов работы для комнаты',
    PRIMARY KEY (room_id, appliance_id),
    KEY idx_room_appliance_appliance (appliance_id),
    CONSTRAINT fk_ra_room      FOREIGN KEY (room_id)      REFERENCES room (id)      ON DELETE CASCADE,
    CONSTRAINT fk_ra_appliance FOREIGN KEY (appliance_id) REFERENCES appliance (id),
    CONSTRAINT chk_ra_qty     CHECK (quantity BETWEEN 1 AND 99),
    CONSTRAINT chk_ra_hours   CHECK (hours_override IS NULL OR (hours_override >= 0 AND hours_override <= 24))
) ENGINE = InnoDB COMMENT = 'M:N: приборы в комнате с количеством';

CREATE TABLE player (
    id            BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT,
    username      VARCHAR(32)       NOT NULL COMMENT 'Уникальный логин',
    display_name  VARCHAR(64)       NOT NULL COMMENT 'Отображаемое имя',
    email         VARCHAR(128)          NULL,
    password_hash VARCHAR(255)          NULL COMMENT 'BCrypt; NULL = гостевой вход',
    is_guest      TINYINT(1)        NOT NULL DEFAULT 0,
    xp            INT UNSIGNED      NOT NULL DEFAULT 0,
    coins         INT UNSIGNED      NOT NULL DEFAULT 0,
    level_no      SMALLINT UNSIGNED NOT NULL DEFAULT 1,
    created_at    DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_seen_at  DATETIME              NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_player_username (username),
    UNIQUE KEY uq_player_email (email),
    KEY idx_player_xp (xp DESC),
    KEY idx_player_created (created_at)
) ENGINE = InnoDB COMMENT = 'Игроки; гость создаётся без пароля';

CREATE TABLE achievement (
    id           SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    code         VARCHAR(48)       NOT NULL,
    title        VARCHAR(96)       NOT NULL,
    description  VARCHAR(512)      NOT NULL,
    icon         VARCHAR(64)           NULL,
    criterion    ENUM('TOTAL_CORRECT','STREAK','SESSIONS_FINISHED','KWH_SAVED',
                      'COINS_EARNED','TOPIC_MASTERY','LEVEL_REACHED','PERFECT_SESSION') NOT NULL,
    threshold    DECIMAL(12,2)     NOT NULL,
    reward_coins INT UNSIGNED      NOT NULL DEFAULT 0,
    reward_xp    INT UNSIGNED      NOT NULL DEFAULT 0,
    sort_order   SMALLINT          NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_achievement_code (code),
    KEY idx_achievement_criterion (criterion),
    CONSTRAINT chk_achievement_threshold CHECK (threshold > 0)
) ENGINE = InnoDB COMMENT = 'Достижения с порогом срабатывания';

CREATE TABLE game_session (
    id                  BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT,
    player_id           BIGINT UNSIGNED   NOT NULL,
    mode                ENUM('QUIZ','REVIEW','SIMULATION') NOT NULL,
    topic_category_id   SMALLINT UNSIGNED     NULL,
    difficulty_level_id TINYINT UNSIGNED      NULL,
    room_id             INT UNSIGNED          NULL,
    status              ENUM('ACTIVE','FINISHED','ABANDONED') NOT NULL DEFAULT 'ACTIVE',
    question_count      SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    joker_count         TINYINT UNSIGNED  NOT NULL DEFAULT 0,
    correct_count       SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    wrong_count         SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    score               INT UNSIGNED      NOT NULL DEFAULT 0,
    xp_earned           INT UNSIGNED      NOT NULL DEFAULT 0,
    coins_earned        INT UNSIGNED      NOT NULL DEFAULT 0,
    started_at          DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    finished_at         DATETIME              NULL,
    PRIMARY KEY (id),
    KEY idx_session_player_started (player_id, started_at DESC),
    KEY idx_session_mode_status (mode, status),
    KEY idx_session_room (room_id),
    CONSTRAINT fk_session_player     FOREIGN KEY (player_id)           REFERENCES player (id)           ON DELETE CASCADE,
    CONSTRAINT fk_session_category   FOREIGN KEY (topic_category_id)   REFERENCES topic_category (id),
    CONSTRAINT fk_session_difficulty FOREIGN KEY (difficulty_level_id) REFERENCES difficulty_level (id),
    CONSTRAINT fk_session_room       FOREIGN KEY (room_id)             REFERENCES room (id),
    CONSTRAINT chk_session_finished CHECK (finished_at IS NULL OR finished_at >= started_at)
) ENGINE = InnoDB COMMENT = 'Сессии: викторина, повторение, симулятор';

CREATE TABLE session_question (
    session_id  BIGINT UNSIGNED   NOT NULL,
    question_id INT UNSIGNED      NOT NULL,
    position    SMALLINT UNSIGNED NOT NULL,
    joker_used  ENUM('NONE','FIFTY_FIFTY','SKIP','HINT') NOT NULL DEFAULT 'NONE',
    PRIMARY KEY (session_id, question_id),
    UNIQUE KEY uq_session_question_pos (session_id, position),
    KEY idx_session_question_question (question_id),
    CONSTRAINT fk_sq_session  FOREIGN KEY (session_id)  REFERENCES game_session (id) ON DELETE CASCADE,
    CONSTRAINT fk_sq_question FOREIGN KEY (question_id) REFERENCES question (id)
) ENGINE = InnoDB COMMENT = 'Состав сессии с фиксированным порядком';

CREATE TABLE player_answer (
    id             BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT,
    session_id     BIGINT UNSIGNED   NOT NULL,
    question_id    INT UNSIGNED      NOT NULL,
    is_correct     TINYINT(1)        NOT NULL,
    response_ms    INT UNSIGNED      NOT NULL DEFAULT 0,
    points_awarded SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    numeric_given  DECIMAL(12,4)         NULL COMMENT 'Ответ для NUMERIC',
    answered_at    DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_player_answer (session_id, question_id),
    KEY idx_player_answer_session (session_id),
    KEY idx_player_answer_question (question_id),
    KEY idx_player_answer_time (answered_at),
    CONSTRAINT fk_pa_session_question FOREIGN KEY (session_id, question_id)
        REFERENCES session_question (session_id, question_id) ON DELETE CASCADE
) ENGINE = InnoDB COMMENT = 'Факт ответа: один ответ на вопрос в сессии';

CREATE TABLE player_answer_option (
    player_answer_id BIGINT UNSIGNED   NOT NULL,
    option_id        INT UNSIGNED      NOT NULL,
    PRIMARY KEY (player_answer_id, option_id),
    KEY idx_pao_option (option_id),
    CONSTRAINT fk_pao_answer FOREIGN KEY (player_answer_id) REFERENCES player_answer (id) ON DELETE CASCADE,
    CONSTRAINT fk_pao_option FOREIGN KEY (option_id)        REFERENCES answer_option (id)
) ENGINE = InnoDB COMMENT = 'Выбранные варианты ответа (нормализация вместо JSON-массива)';

CREATE TABLE question_progress (
    player_id        BIGINT UNSIGNED   NOT NULL,
    question_id      INT UNSIGNED      NOT NULL,
    ease_factor      DECIMAL(4,2)      NOT NULL DEFAULT 2.50,
    interval_days    SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    repetitions      SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    correct_streak   SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    wrong_count      SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    last_answered_at DATETIME              NULL,
    next_review_at   DATETIME              NULL,
    PRIMARY KEY (player_id, question_id),
    KEY idx_progress_due (next_review_at),
    KEY idx_progress_player (player_id),
    KEY idx_progress_question (question_id),
    CONSTRAINT fk_progress_player   FOREIGN KEY (player_id)   REFERENCES player (id)   ON DELETE CASCADE,
    CONSTRAINT fk_progress_question FOREIGN KEY (question_id) REFERENCES question (id) ON DELETE CASCADE,
    CONSTRAINT chk_progress_ease     CHECK (ease_factor BETWEEN 1.30 AND 3.50),
    CONSTRAINT chk_progress_interval CHECK (interval_days <= 3650)
) ENGINE = InnoDB COMMENT = 'Интервальное повторение SM-2 по каждому вопросу';

CREATE TABLE player_achievement (
    player_id    BIGINT UNSIGNED   NOT NULL,
    achievement_id SMALLINT UNSIGNED NOT NULL,
    progress_value DECIMAL(12,2)   NOT NULL DEFAULT 0 COMMENT 'Значение на момент выдачи',
    reward_claimed TINYINT(1)      NOT NULL DEFAULT 0 COMMENT 'Награда уже начислена',
    unlocked_at  DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (player_id, achievement_id),
    KEY idx_player_achievement_ach (achievement_id),
    KEY idx_player_achievement_time (unlocked_at),
    CONSTRAINT fk_pa_player      FOREIGN KEY (player_id)      REFERENCES player (id)      ON DELETE CASCADE,
    CONSTRAINT fk_pa_achievement FOREIGN KEY (achievement_id) REFERENCES achievement (id) ON DELETE CASCADE
) ENGINE = InnoDB COMMENT = 'M:N: игроки ↔ достижения';

CREATE TABLE simulation_step (
    id               BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT,
    session_id       BIGINT UNSIGNED   NOT NULL,
    step_no          SMALLINT UNSIGNED NOT NULL,
    appliance_id     INT UNSIGNED          NULL,
    saving_action_id INT UNSIGNED          NULL,
    kwh_before       DECIMAL(12,3)     NOT NULL,
    kwh_after        DECIMAL(12,3)     NOT NULL,
    saving_kwh       DECIMAL(12,3)     NOT NULL,
    saving_rub       DECIMAL(12,2)     NOT NULL DEFAULT 0,
    applied_at       DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_simulation_step (session_id, step_no),
    KEY idx_sim_step_action (saving_action_id),
    KEY idx_sim_step_appliance (appliance_id),
    CONSTRAINT fk_sim_step_session   FOREIGN KEY (session_id)       REFERENCES game_session (id) ON DELETE CASCADE,
    CONSTRAINT fk_sim_step_appliance FOREIGN KEY (appliance_id)     REFERENCES appliance (id),
    CONSTRAINT fk_sim_step_action    FOREIGN KEY (saving_action_id) REFERENCES saving_action (id),
    CONSTRAINT chk_sim_step_saving CHECK (saving_kwh >= 0),
    CONSTRAINT chk_sim_step_after  CHECK (kwh_after >= 0)
) ENGINE = InnoDB COMMENT = 'История шагов симулятора: кВт·ч до/после';

CREATE TABLE question_audit (
    id          BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT,
    question_id INT UNSIGNED      NOT NULL,
    operation   ENUM('INSERT','UPDATE','DELETE') NOT NULL,
    changed_by  VARCHAR(64)       NOT NULL DEFAULT 'unknown',
    changed_at  DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    old_row     JSON                  NULL,
    new_row     JSON                  NULL,
    PRIMARY KEY (id),
    KEY idx_question_audit_question (question_id),
    KEY idx_question_audit_time (changed_at)
) ENGINE = InnoDB COMMENT = 'Журнал аудита изменений вопросов';
