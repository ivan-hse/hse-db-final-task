-- Анализ ошибок по темам и результатов ученика.

-- 1. Доля неверных и частично верных ответов по темам информатики за 1–27 октября 2026 года.
WITH topic_stats AS (
    SELECT t.topic_id, t.topic_name, t.subject_code,
           COUNT(*) AS checked, COUNT(DISTINCT x.student_id) AS students,
           COUNT(*) FILTER (WHERE x.result_code = 'WRONG') AS wrong,
           COUNT(*) FILTER (WHERE x.result_code = 'PARTIAL') AS partial
    FROM tutoring.attempt x
    INNER JOIN tutoring.task_topic tt ON tt.task_id = x.task_id
    INNER JOIN tutoring.topic t ON t.topic_id = tt.topic_id
    WHERE t.subject_code = 'INF' AND x.result_code IS NOT NULL
      AND CAST(x.submitted_at AT TIME ZONE 'Europe/Moscow' AS date)
          BETWEEN DATE '2026-10-01' AND DATE '2026-10-27'
    GROUP BY t.topic_id, t.topic_name, t.subject_code
    HAVING COUNT(*) >= 3
)
SELECT s.subject_name, ts.topic_name, ts.students, ts.checked, ts.wrong,
       ROUND(100.0 * ts.wrong / ts.checked, 1) AS wrong_pct,
       ROUND(100.0 * ts.partial / ts.checked, 1) AS partial_pct
FROM topic_stats ts
INNER JOIN tutoring.subject s ON s.subject_code = ts.subject_code
ORDER BY wrong_pct DESC, checked DESC, ts.topic_id;

-- 2. Число попыток Петра Иванова по каждому заданию группы 1, включая задания без ответа.
SELECT l.lesson_id, CAST(l.planned_start AT TIME ZONE 'Europe/Moscow' AS date) AS lesson_date,
       t.task_id, t.condition_text, a.is_mandatory, COUNT(x.attempt_id) AS attempts
FROM tutoring.lesson l
INNER JOIN tutoring.assignment_task a ON a.lesson_id = l.lesson_id
INNER JOIN tutoring.task t ON t.task_id = a.task_id
LEFT JOIN tutoring.attempt x ON x.lesson_id = a.lesson_id AND x.task_id = a.task_id
                             AND x.student_id = 1
WHERE l.group_id = 1 AND l.status_code = 'DONE'
GROUP BY l.lesson_id, l.planned_start, t.task_id, t.condition_text, a.is_mandatory
ORDER BY l.planned_start, l.lesson_id, t.task_id;

-- 3. Номер попытки, предыдущая оценка и лучший результат ученика по каждому назначению.
SELECT x.lesson_id, x.task_id, ROW_NUMBER() OVER w AS attempt_number,
       x.submitted_at AT TIME ZONE 'Europe/Moscow' AS submitted_at, r.result_name,
       LAG(r.result_name) OVER w AS previous_result,
       MAX(r.result_rank) OVER w AS best_rank
FROM tutoring.attempt x
LEFT JOIN tutoring.check_result r ON r.result_code = x.result_code
WHERE x.student_id = 1
WINDOW w AS (
    PARTITION BY x.lesson_id, x.task_id
    ORDER BY x.submitted_at
)
ORDER BY x.lesson_id, x.task_id, attempt_number;
