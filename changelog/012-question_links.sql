--liquibase formatted sql

--changeset energy-effect:V12

CREATE TABLE question_appliance (
    question_id  INT UNSIGNED NOT NULL,
    appliance_id INT UNSIGNED NOT NULL,
    PRIMARY KEY (question_id, appliance_id),
    KEY idx_qa_appliance (appliance_id),
    CONSTRAINT fk_qa_question
        FOREIGN KEY (question_id)  REFERENCES question (id)  ON DELETE CASCADE,
    CONSTRAINT fk_qa_appliance
        FOREIGN KEY (appliance_id) REFERENCES appliance (id) ON DELETE CASCADE
) ENGINE = InnoDB COMMENT = 'M:N: вопрос банка ↔ бытовой прибор';

CREATE TABLE question_saving_action (
    question_id      INT UNSIGNED NOT NULL,
    saving_action_id INT UNSIGNED NOT NULL,
    PRIMARY KEY (question_id, saving_action_id),
    KEY idx_qsa_action (saving_action_id),
    CONSTRAINT fk_qsa_question
        FOREIGN KEY (question_id)      REFERENCES question (id)      ON DELETE CASCADE,
    CONSTRAINT fk_qsa_action
        FOREIGN KEY (saving_action_id) REFERENCES saving_action (id) ON DELETE CASCADE
) ENGINE = InnoDB COMMENT = 'M:N: вопрос банка ↔ способ энергосбережения';
