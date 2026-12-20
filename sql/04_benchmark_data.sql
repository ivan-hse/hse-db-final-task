-- Генерация 150 000 дополнительных попыток для проверки производительности.

BEGIN;

INSERT INTO tutoring.study_group (subject_code, group_name, created_on)
SELECT 'INF', 'Практикум ' || i, DATE '2024-09-01'
FROM generate_series(1, 60) AS g(i) ORDER BY i;

INSERT INTO tutoring.student (last_name, first_name, email, registered_on)
SELECT 'Ученик', 'Практикума', 'practice' || i || '@example.org', DATE '2024-09-01'
FROM generate_series(1, 600) AS s(i) ORDER BY i;

INSERT INTO tutoring.membership (group_id, student_id, join_date)
SELECT 5 + i / 10, 10 + i, DATE '2024-09-01'
FROM generate_series(0, 599) AS s(i);

INSERT INTO tutoring.lesson (group_id, planned_start, duration_minutes, status_code)
SELECT 5 + i % 60, TIMESTAMPTZ '2024-10-07 08:00+03'
       + (i / 4) * INTERVAL '24 hours' + (i % 4) * INTERVAL '2 hours', 60, 'DONE'
FROM generate_series(0, 2999) AS lessons(i) ORDER BY i;

INSERT INTO tutoring.task (condition_text, difficulty, created_on)
SELECT 'Практикум. Объясните решение варианта ' || i, 1 + i % 3, DATE '2024-09-01'
FROM generate_series(1, 300) AS tasks(i) ORDER BY i;

INSERT INTO tutoring.task_topic (task_id, topic_id)
SELECT 17 + i, CASE i % 6
    WHEN 0 THEN 2 WHEN 1 THEN 3 WHEN 2 THEN 4
    WHEN 3 THEN 6 WHEN 4 THEN 8 ELSE 9 END
FROM generate_series(0, 299) AS tasks(i);

INSERT INTO tutoring.assignment_task (lesson_id, task_id)
SELECT lesson_id, 17 + ((lesson_id - 18) / 60 * 5 + (group_id - 4) * 7 + i) % 300
FROM tutoring.lesson CROSS JOIN generate_series(0, 4) AS tasks(i)
WHERE group_id BETWEEN 5 AND 64;

WITH answers AS (
    SELECT m.student_id, a.lesson_id, a.task_id,
           l.planned_start + INTERVAL '2 hours'
               + ((m.student_id * 13 + a.task_id) % 90) * INTERVAL '1 minute' AS sent,
           (m.student_id * 31 + a.task_id * 13 + a.lesson_id * 7) % 23 AS score
    FROM tutoring.lesson l
    INNER JOIN tutoring.membership m ON m.group_id = l.group_id
    INNER JOIN tutoring.assignment_task a ON a.lesson_id = l.lesson_id
    WHERE l.group_id BETWEEN 5 AND 64
)
INSERT INTO tutoring.attempt (student_id, lesson_id, task_id, submitted_at,
                              answer_text, result_code, checked_at)
SELECT student_id, lesson_id, task_id, sent,
       'Решение варианта от участника ' || student_id,
       CASE WHEN score = 0 THEN NULL WHEN score < 6 THEN 'WRONG'
            WHEN score < 10 THEN 'PARTIAL' ELSE 'CORRECT' END,
       CASE WHEN score <> 0 THEN sent + INTERVAL '30 minutes' END
FROM answers ORDER BY sent, student_id, task_id;
COMMIT;
