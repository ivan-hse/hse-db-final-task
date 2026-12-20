-- Сравнение планов запроса по темам при отборе по дате, по интервалу и по интервалу с индексом.

BEGIN;

ANALYZE tutoring.attempt, tutoring.task_topic, tutoring.topic, tutoring.subject;

EXPLAIN (ANALYZE, BUFFERS)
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

EXPLAIN (ANALYZE, BUFFERS)
WITH topic_stats AS (
    SELECT t.topic_id, t.topic_name, t.subject_code,
           COUNT(*) AS checked, COUNT(DISTINCT x.student_id) AS students,
           COUNT(*) FILTER (WHERE x.result_code = 'WRONG') AS wrong,
           COUNT(*) FILTER (WHERE x.result_code = 'PARTIAL') AS partial
    FROM tutoring.attempt x
    INNER JOIN tutoring.task_topic tt ON tt.task_id = x.task_id
    INNER JOIN tutoring.topic t ON t.topic_id = tt.topic_id
    WHERE t.subject_code = 'INF' AND x.result_code IS NOT NULL
      AND x.submitted_at >= TIMESTAMPTZ '2026-10-01 00:00+03'
      AND x.submitted_at < TIMESTAMPTZ '2026-10-28 00:00+03'
    GROUP BY t.topic_id, t.topic_name, t.subject_code
    HAVING COUNT(*) >= 3
)
SELECT s.subject_name, ts.topic_name, ts.students, ts.checked, ts.wrong,
       ROUND(100.0 * ts.wrong / ts.checked, 1) AS wrong_pct,
       ROUND(100.0 * ts.partial / ts.checked, 1) AS partial_pct
FROM topic_stats ts
INNER JOIN tutoring.subject s ON s.subject_code = ts.subject_code
ORDER BY wrong_pct DESC, checked DESC, ts.topic_id;

CREATE INDEX attempt_checked_time_idx ON tutoring.attempt (submitted_at)
    INCLUDE (task_id, student_id, result_code) WHERE result_code IS NOT NULL;

EXPLAIN (ANALYZE, BUFFERS)
WITH topic_stats AS (
    SELECT t.topic_id, t.topic_name, t.subject_code,
           COUNT(*) AS checked, COUNT(DISTINCT x.student_id) AS students,
           COUNT(*) FILTER (WHERE x.result_code = 'WRONG') AS wrong,
           COUNT(*) FILTER (WHERE x.result_code = 'PARTIAL') AS partial
    FROM tutoring.attempt x
    INNER JOIN tutoring.task_topic tt ON tt.task_id = x.task_id
    INNER JOIN tutoring.topic t ON t.topic_id = tt.topic_id
    WHERE t.subject_code = 'INF' AND x.result_code IS NOT NULL
      AND x.submitted_at >= TIMESTAMPTZ '2026-10-01 00:00+03'
      AND x.submitted_at < TIMESTAMPTZ '2026-10-28 00:00+03'
    GROUP BY t.topic_id, t.topic_name, t.subject_code
    HAVING COUNT(*) >= 3
)
SELECT s.subject_name, ts.topic_name, ts.students, ts.checked, ts.wrong,
       ROUND(100.0 * ts.wrong / ts.checked, 1) AS wrong_pct,
       ROUND(100.0 * ts.partial / ts.checked, 1) AS partial_pct
FROM topic_stats ts
INNER JOIN tutoring.subject s ON s.subject_code = ts.subject_code
ORDER BY wrong_pct DESC, checked DESC, ts.topic_id;

ROLLBACK;
