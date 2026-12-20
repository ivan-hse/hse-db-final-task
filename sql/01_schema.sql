-- Создание таблиц, ограничений, индексов и триггеров схемы tutoring.

BEGIN;
CREATE SCHEMA tutoring;

CREATE TABLE tutoring.subject (
    subject_code varchar(10) PRIMARY KEY,
    subject_name varchar(100) NOT NULL UNIQUE CHECK (trim(subject_name) <> '')
);

CREATE TABLE tutoring.topic (
    topic_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subject_code varchar(10) NOT NULL REFERENCES tutoring.subject,
    parent_topic_id integer,
    topic_name varchar(200) NOT NULL CHECK (trim(topic_name) <> ''),
    UNIQUE NULLS NOT DISTINCT (subject_code, parent_topic_id, topic_name),
    UNIQUE (subject_code, topic_id),
    FOREIGN KEY (subject_code, parent_topic_id) REFERENCES tutoring.topic (subject_code, topic_id),
    CHECK (parent_topic_id <> topic_id)
);

CREATE TABLE tutoring.codifier_element (
    element_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    exam_type varchar(3) NOT NULL CHECK (exam_type IN ('ЕГЭ', 'ОГЭ')),
    exam_year integer NOT NULL DEFAULT EXTRACT(YEAR FROM CURRENT_DATE)
        CHECK (exam_year BETWEEN 1000 AND EXTRACT(YEAR FROM CURRENT_DATE) + 1),
    subject_code varchar(10) NOT NULL REFERENCES tutoring.subject,
    element_code varchar(20) NOT NULL,
    element_name varchar(1000) NOT NULL CHECK (trim(element_name) <> ''),
    UNIQUE (exam_type, exam_year, subject_code, element_code)
);

CREATE TABLE tutoring.topic_element (
    topic_id integer REFERENCES tutoring.topic,
    element_id integer REFERENCES tutoring.codifier_element,
    PRIMARY KEY (topic_id, element_id)
);

CREATE TABLE tutoring.student (
    student_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    last_name varchar(50) NOT NULL CHECK (trim(last_name) <> ''),
    first_name varchar(50) NOT NULL CHECK (trim(first_name) <> ''),
    middle_name varchar(50),
    email varchar(254) NOT NULL UNIQUE CHECK (email = lower(email) AND email LIKE '_%@_%._%'),
    phone varchar(16),
    registered_on date NOT NULL DEFAULT CURRENT_DATE CHECK (registered_on <= CURRENT_DATE)
);

CREATE TABLE tutoring.study_group (
    group_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subject_code varchar(10) NOT NULL REFERENCES tutoring.subject,
    group_name varchar(100) NOT NULL UNIQUE CHECK (trim(group_name) <> ''),
    group_format varchar(3) NOT NULL DEFAULT 'GRP' CHECK (group_format IN ('IND', 'GRP')),
    created_on date NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE tutoring.membership (
    group_id integer REFERENCES tutoring.study_group,
    student_id integer REFERENCES tutoring.student,
    join_date date DEFAULT CURRENT_DATE,
    leave_date date CHECK (leave_date > join_date),
    PRIMARY KEY (group_id, student_id, join_date)
);

CREATE TABLE tutoring.lesson_status (
    status_code varchar(4) PRIMARY KEY CHECK (status_code IN ('PLAN', 'DONE', 'CANC')),
    status_name varchar(30) NOT NULL UNIQUE
);

CREATE TABLE tutoring.lesson (
    lesson_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    group_id integer NOT NULL REFERENCES tutoring.study_group,
    planned_start timestamptz NOT NULL,
    duration_minutes integer NOT NULL DEFAULT 60 CHECK (duration_minutes > 0),
    status_code varchar(4) NOT NULL DEFAULT 'PLAN' REFERENCES tutoring.lesson_status
);

CREATE TABLE tutoring.task (
    task_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    condition_text varchar(10000) NOT NULL CHECK (trim(condition_text) <> ''),
    reference_answer varchar(500) CHECK (trim(reference_answer) <> ''),
    difficulty integer NOT NULL DEFAULT 2 CHECK (difficulty BETWEEN 1 AND 3),
    created_on date NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE tutoring.task_topic (
    task_id integer REFERENCES tutoring.task,
    topic_id integer REFERENCES tutoring.topic,
    PRIMARY KEY (task_id, topic_id)
);

CREATE TABLE tutoring.assignment_task (
    lesson_id integer REFERENCES tutoring.lesson,
    task_id integer REFERENCES tutoring.task,
    is_mandatory boolean NOT NULL DEFAULT true,
    PRIMARY KEY (lesson_id, task_id)
);

CREATE TABLE tutoring.check_result (
    result_code varchar(7) PRIMARY KEY CHECK (result_code IN ('WRONG', 'PARTIAL', 'CORRECT')),
    result_name varchar(20) NOT NULL UNIQUE,
    result_rank integer NOT NULL UNIQUE CHECK (result_rank BETWEEN 1 AND 3)
);

CREATE TABLE tutoring.attempt (
    attempt_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    student_id integer NOT NULL REFERENCES tutoring.student,
    lesson_id integer NOT NULL,
    task_id integer NOT NULL,
    submitted_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    answer_text varchar(10000) NOT NULL CHECK (trim(answer_text) <> ''),
    result_code varchar(7) REFERENCES tutoring.check_result,
    teacher_comment varchar(2000),
    checked_at timestamptz,
    FOREIGN KEY (lesson_id, task_id) REFERENCES tutoring.assignment_task,
    UNIQUE (student_id, lesson_id, task_id, submitted_at),
    CHECK ((result_code IS NULL AND checked_at IS NULL) OR
           (result_code IS NOT NULL AND checked_at IS NOT NULL)),
    CHECK (teacher_comment IS NULL OR result_code IS NOT NULL),
    CHECK (checked_at >= submitted_at)
);

CREATE INDEX topic_parent_idx ON tutoring.topic (parent_topic_id);
CREATE INDEX membership_student_idx ON tutoring.membership (student_id);
CREATE INDEX lesson_group_start_idx ON tutoring.lesson (group_id, planned_start);
CREATE INDEX task_topic_topic_idx ON tutoring.task_topic (topic_id);

CREATE FUNCTION tutoring.check_task_topics() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM tutoring.task t
        LEFT JOIN tutoring.task_topic tt ON tt.task_id = t.task_id
        WHERE tt.topic_id IS NULL
    ) THEN
        RAISE EXCEPTION 'У каждого задания должна быть хотя бы одна тема';
    END IF;
    RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER task_requires_topic
AFTER INSERT OR UPDATE OF task_id ON tutoring.task
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION tutoring.check_task_topics();

CREATE CONSTRAINT TRIGGER task_topic_required
AFTER DELETE OR UPDATE OF task_id ON tutoring.task_topic
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION tutoring.check_task_topics();

CREATE TRIGGER task_topic_truncate_guard AFTER TRUNCATE ON tutoring.task_topic
FOR EACH STATEMENT EXECUTE FUNCTION tutoring.check_task_topics();

COMMIT;
