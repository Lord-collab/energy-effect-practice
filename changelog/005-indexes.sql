--liquibase formatted sql

--changeset energy-effect:V5

CREATE INDEX idx_answer_lookup ON answer_option (question_id, is_correct, position);

CREATE INDEX idx_question_pick ON question (topic_id, is_published, difficulty_level_id);

CREATE INDEX idx_progress_player_due ON question_progress (player_id, next_review_at);

CREATE INDEX idx_session_player_mode ON game_session (player_id, mode, status);

CREATE INDEX idx_answer_session_correct ON player_answer (session_id, is_correct);

CREATE INDEX idx_answer_response_time ON player_answer (response_ms);

CREATE INDEX idx_room_appliance_online ON room_appliance (room_id, is_online);

CREATE INDEX idx_sim_step_session_order ON simulation_step (session_id, step_no);

CREATE INDEX idx_player_leaderboard ON player (xp, coins);

CREATE INDEX idx_achievement_sort ON achievement (sort_order, criterion);

CREATE INDEX idx_appliance_title ON appliance (title);

CREATE INDEX idx_tag_title ON tag (title);

CREATE INDEX idx_audit_question_time ON question_audit (question_id, changed_at);

CREATE INDEX idx_answer_player_question ON player_answer (question_id, is_correct);
