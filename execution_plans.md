# Анализ запроса по проблемным темам

Первый запрос из [03_queries.sql](sql/03_queries.sql) считает долю ошибок по темам информатики за 1–27 октября 2026 года. В эксперименте сравниваются три способа отбора проверенных попыток за этот период.

## Условия эксперимента

В базе PostgreSQL 18.6 хранится 150 059 попыток, из них 143 537 проверены. Условию по времени отправки и наличию оценки соответствует 5 021 строка. После отбора предмета и группировки все три варианта дают одинаковый результат из шести строк.

## Измерения

Время указано в миллисекундах. После прогрева кеша время выполнения каждого варианта измерили пять раз и сравнили медианы. Счетчики буферов относятся ко всему плану.

| Вариант | 1 | 2 | 3 | 4 | 5 | Медиана | Shared hit | Shared read |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| A | 28,289 | 29,510 | 29,181 | 29,400 | 27,754 | 29,181 | 2622 | 0 |
| B | 12,618 | 13,602 | 13,210 | 14,012 | 13,287 | 13,287 | 2591 | 0 |
| C | 4,926 | 4,191 | 3,983 | 3,888 | 3,884 | 3,983 | 179 | 0 |

Переход от даты к интервалу сократил медиану на 54,5 %. Добавление индекса сократило ее еще на 70,0 % относительно варианта B. Вариант C выполнился в 7,33 раза быстрее варианта A. Выигрыш зависит от доли выбранных строк и состояния кеша.

## Разбор планов

Ниже приведены фрагменты вывода PostgreSQL, начиная с сортировки результата. Они показывают соединения, группировку и способ доступа к таблице `attempt`. Для иллюстрации взято отдельное выполнение каждого варианта. Значения `Execution Time` в этих фрагментах не входят в расчет медиан.

### A. Отбор по московской дате

Для каждой строки PostgreSQL переводит время отправки в московское время и извлекает дату. При параллельном сканировании таблицы два процесса отобрали в сумме 5 021 строку. Узел `Gather Merge` объединил упорядоченные потоки перед группировкой.

```text
  ->  Sort  (cost=5888.64..5888.65 rows=3 width=144) (actual time=28.182..28.763 rows=6.00 loops=1)
        Sort Key: (round(((100.0 * ((count(*) FILTER (WHERE ((x.result_code)::text = 'WRONG'::text))))::numeric) / ((count(*)))::numeric), 1)) DESC, (count(*)) DESC, t.topic_id
        Sort Method: quicksort  Memory: 25kB
        Buffers: shared hit=2622
        ->  Hash Join  (cost=5830.78..5888.62 rows=3 width=144) (actual time=26.914..28.759 rows=6.00 loops=1)
              Hash Cond: ((t.subject_code)::text = (s.subject_code)::text)
              Buffers: shared hit=2622
              ->  GroupAggregate  (cost=5829.71..5887.42 rows=3 width=67) (actual time=26.906..28.747 rows=6.00 loops=1)
                    Group Key: t.topic_id
                    Filter: (count(*) >= 3)
                    Buffers: shared hit=2621
                    ->  Gather Merge  (cost=5829.71..5881.01 rows=360 width=46) (actual time=26.623..28.278 rows=5011.00 loops=1)
                          Workers Planned: 1
                          Workers Launched: 1
                          Buffers: shared hit=2621
                          ->  Incremental Sort  (cost=4829.70..4840.50 rows=212 width=46) (actual time=24.940..25.582 rows=2505.50 loops=2)
                                Sort Key: t.topic_id, x.student_id
                                Presorted Key: t.topic_id
                                Full-sort Groups: 6  Sort Method: quicksort  Average Memory: 28kB  Peak Memory: 28kB
                                Pre-sorted Groups: 6  Sort Method: quicksort  Average Memory: 49kB  Peak Memory: 49kB
                                Buffers: shared hit=2621
                                Worker 0:  Full-sort Groups: 6  Sort Method: quicksort  Average Memory: 28kB  Peak Memory: 28kB
                                  Pre-sorted Groups: 6  Sort Method: quicksort  Average Memory: 46kB  Peak Memory: 46kB
                                ->  Merge Join  (cost=4829.04..4833.32 rows=212 width=46) (actual time=24.806..25.078 rows=2505.50 loops=2)
                                      Merge Cond: (tt.topic_id = t.topic_id)
                                      Buffers: shared hit=2593
                                      ->  Sort  (cost=4827.67..4828.73 rows=423 width=15) (actual time=24.780..24.836 rows=2506.00 loops=2)
                                            Sort Key: tt.topic_id
                                            Sort Method: quicksort  Memory: 180kB
                                            Buffers: shared hit=2591
                                            Worker 0:  Sort Method: quicksort  Memory: 171kB
                                            ->  Hash Join  (cost=9.13..4809.22 rows=423 width=15) (actual time=10.715..24.578 rows=2514.00 loops=2)
                                                  Hash Cond: (x.task_id = tt.task_id)
                                                  Buffers: shared hit=2591
                                                  ->  Parallel Seq Scan on attempt x  (cost=0.00..4793.75 rows=422 width=15) (actual time=10.640..24.256 rows=2510.50 loops=2)
                                                        Filter: ((result_code IS NOT NULL) AND (((submitted_at AT TIME ZONE 'Europe/Moscow'::text))::date >= '2026-10-01'::date) AND (((submitted_at AT TIME ZONE 'Europe/Moscow'::text))::date <= '2026-10-27'::date))
                                                        Rows Removed by Filter: 72519
                                                        Buffers: shared hit=2587
                                                  ->  Hash  (cost=5.17..5.17 rows=317 width=8) (actual time=0.068..0.068 rows=317.00 loops=2)
                                                        Buckets: 1024  Batches: 1  Memory Usage: 21kB
                                                        Buffers: shared hit=4
                                                        ->  Seq Scan on task_topic tt  (cost=0.00..5.17 rows=317 width=8) (actual time=0.042..0.051 rows=317.00 loops=2)
                                                              Buffers: shared hit=4
                                      ->  Sort  (cost=1.37..1.39 rows=9 width=35) (actual time=0.024..0.024 rows=9.00 loops=2)
                                            Sort Key: t.topic_id
                                            Sort Method: quicksort  Memory: 25kB
                                            Buffers: shared hit=2
                                            Worker 0:  Sort Method: quicksort  Memory: 25kB
                                            ->  Seq Scan on topic t  (cost=0.00..1.23 rows=9 width=35) (actual time=0.017..0.018 rows=9.00 loops=2)
                                                  Filter: ((subject_code)::text = 'INF'::text)
                                                  Rows Removed by Filter: 9
                                                  Buffers: shared hit=2
              ->  Hash  (cost=1.03..1.03 rows=3 width=29) (actual time=0.004..0.004 rows=3.00 loops=1)
                    Buckets: 1024  Batches: 1  Memory Usage: 9kB
                    Buffers: shared hit=1
                    ->  Seq Scan on subject s  (cost=0.00..1.03 rows=3 width=29) (actual time=0.002..0.003 rows=3.00 loops=1)
                          Buffers: shared hit=1
Planning:
  Buffers: shared hit=12
Planning Time: 0.238 ms
Execution Time: 28.790 ms
```

### B. Отбор по интервалу

Условия по `submitted_at` включают начало 1 октября и исключают начало 28 октября. Вычислять дату для каждой записи не требуется. При последовательном сканировании сервер отбрасывает 145 038 строк.

```text
  ->  Sort  (cost=5080.81..5080.82 rows=3 width=144) (actual time=12.523..12.525 rows=6.00 loops=1)
        Sort Key: (round(((100.0 * ((count(*) FILTER (WHERE ((x.result_code)::text = 'WRONG'::text))))::numeric) / ((count(*)))::numeric), 1)) DESC, (count(*)) DESC, t.topic_id
        Sort Method: quicksort  Memory: 25kB
        Buffers: shared hit=2591
        ->  Hash Join  (cost=5031.07..5080.79 rows=3 width=144) (actual time=12.049..12.520 rows=6.00 loops=1)
              Hash Cond: ((t.subject_code)::text = (s.subject_code)::text)
              Buffers: shared hit=2591
              ->  GroupAggregate  (cost=5030.00..5079.59 rows=3 width=67) (actual time=12.040..12.508 rows=6.00 loops=1)
                    Group Key: t.topic_id
                    Filter: (count(*) >= 3)
                    Buffers: shared hit=2590
                    ->  Sort  (cost=5030.00..5036.19 rows=2474 width=46) (actual time=11.941..12.052 rows=5011.00 loops=1)
                          Sort Key: t.topic_id, x.student_id
                          Sort Method: quicksort  Memory: 532kB
                          Buffers: shared hit=2590
                          ->  Hash Join  (cost=9.51..4890.56 rows=2474 width=46) (actual time=0.072..9.687 rows=5011.00 loops=1)
                                Hash Cond: (x.task_id = tt.task_id)
                                Buffers: shared hit=2590
                                ->  Seq Scan on attempt x  (cost=0.00..4837.89 rows=4933 width=15) (actual time=0.003..9.082 rows=5021.00 loops=1)
                                      Filter: ((result_code IS NOT NULL) AND (submitted_at >= '2026-10-01 00:00:00+03'::timestamp with time zone) AND (submitted_at < '2026-10-28 00:00:00+03'::timestamp with time zone))
                                      Rows Removed by Filter: 145038
                                      Buffers: shared hit=2587
                                ->  Hash  (cost=7.54..7.54 rows=158 width=39) (actual time=0.068..0.069 rows=310.00 loops=1)
                                      Buckets: 1024  Batches: 1  Memory Usage: 31kB
                                      Buffers: shared hit=3
                                      ->  Hash Join  (cost=1.34..7.54 rows=158 width=39) (actual time=0.007..0.046 rows=310.00 loops=1)
                                            Hash Cond: (tt.topic_id = t.topic_id)
                                            Buffers: shared hit=3
                                            ->  Seq Scan on task_topic tt  (cost=0.00..5.17 rows=317 width=8) (actual time=0.002..0.010 rows=317.00 loops=1)
                                                  Buffers: shared hit=2
                                            ->  Hash  (cost=1.23..1.23 rows=9 width=35) (actual time=0.004..0.004 rows=9.00 loops=1)
                                                  Buckets: 1024  Batches: 1  Memory Usage: 9kB
                                                  Buffers: shared hit=1
                                                  ->  Seq Scan on topic t  (cost=0.00..1.23 rows=9 width=35) (actual time=0.001..0.003 rows=9.00 loops=1)
                                                        Filter: ((subject_code)::text = 'INF'::text)
                                                        Rows Removed by Filter: 9
                                                        Buffers: shared hit=1
              ->  Hash  (cost=1.03..1.03 rows=3 width=29) (actual time=0.005..0.005 rows=3.00 loops=1)
                    Buckets: 1024  Batches: 1  Memory Usage: 9kB
                    Buffers: shared hit=1
                    ->  Seq Scan on subject s  (cost=0.00..1.03 rows=3 width=29) (actual time=0.003..0.004 rows=3.00 loops=1)
                          Buffers: shared hit=1
Planning:
  Buffers: shared hit=12
Planning Time: 0.208 ms
Execution Time: 12.555 ms
```

### C. Интервал и частичный индекс

Индекс `attempt_checked_time_idx` содержит только проверенные попытки. Поля `task_id`, `student_id` и `result_code` включены в индекс. Границы интервала используются в `Index Cond`. При `Index Only Scan` сервер все же обратился к таблице 5 021 раз для проверки видимости строк. Это отражает счетчик `Heap Fetches`.

```text
  ->  Sort  (cost=577.58..577.58 rows=3 width=144) (actual time=3.821..3.822 rows=6.00 loops=1)
        Sort Key: (round(((100.0 * ((count(*) FILTER (WHERE ((x.result_code)::text = 'WRONG'::text))))::numeric) / ((count(*)))::numeric), 1)) DESC, (count(*)) DESC, t.topic_id
        Sort Method: quicksort  Memory: 25kB
        Buffers: shared hit=179
        ->  Hash Join  (cost=527.84..577.55 rows=3 width=144) (actual time=3.350..3.819 rows=6.00 loops=1)
              Hash Cond: ((t.subject_code)::text = (s.subject_code)::text)
              Buffers: shared hit=179
              ->  GroupAggregate  (cost=526.77..576.36 rows=3 width=67) (actual time=3.345..3.812 rows=6.00 loops=1)
                    Group Key: t.topic_id
                    Filter: (count(*) >= 3)
                    Buffers: shared hit=178
                    ->  Sort  (cost=526.77..532.95 rows=2474 width=46) (actual time=3.252..3.360 rows=5011.00 loops=1)
                          Sort Key: t.topic_id, x.student_id
                          Sort Method: quicksort  Memory: 532kB
                          Buffers: shared hit=178
                          ->  Hash Join  (cost=9.93..387.33 rows=2474 width=46) (actual time=0.072..1.018 rows=5011.00 loops=1)
                                Hash Cond: (x.task_id = tt.task_id)
                                Buffers: shared hit=178
                                ->  Index Only Scan using attempt_checked_time_idx on attempt x  (cost=0.42..334.65 rows=4933 width=15) (actual time=0.005..0.412 rows=5021.00 loops=1)
                                      Index Cond: ((submitted_at >= '2026-10-01 00:00:00+03'::timestamp with time zone) AND (submitted_at < '2026-10-28 00:00:00+03'::timestamp with time zone))
                                      Heap Fetches: 5021
                                      Index Searches: 1
                                      Buffers: shared hit=175
                                ->  Hash  (cost=7.54..7.54 rows=158 width=39) (actual time=0.067..0.067 rows=310.00 loops=1)
                                      Buckets: 1024  Batches: 1  Memory Usage: 31kB
                                      Buffers: shared hit=3
                                      ->  Hash Join  (cost=1.34..7.54 rows=158 width=39) (actual time=0.007..0.044 rows=310.00 loops=1)
                                            Hash Cond: (tt.topic_id = t.topic_id)
                                            Buffers: shared hit=3
                                            ->  Seq Scan on task_topic tt  (cost=0.00..5.17 rows=317 width=8) (actual time=0.002..0.009 rows=317.00 loops=1)
                                                  Buffers: shared hit=2
                                            ->  Hash  (cost=1.23..1.23 rows=9 width=35) (actual time=0.004..0.004 rows=9.00 loops=1)
                                                  Buckets: 1024  Batches: 1  Memory Usage: 9kB
                                                  Buffers: shared hit=1
                                                  ->  Seq Scan on topic t  (cost=0.00..1.23 rows=9 width=35) (actual time=0.001..0.003 rows=9.00 loops=1)
                                                        Filter: ((subject_code)::text = 'INF'::text)
                                                        Rows Removed by Filter: 9
                                                        Buffers: shared hit=1
              ->  Hash  (cost=1.03..1.03 rows=3 width=29) (actual time=0.003..0.003 rows=3.00 loops=1)
                    Buckets: 1024  Batches: 1  Memory Usage: 9kB
                    Buffers: shared hit=1
                    ->  Seq Scan on subject s  (cost=0.00..1.03 rows=3 width=29) (actual time=0.002..0.002 rows=3.00 loops=1)
                          Buffers: shared hit=1
Planning:
  Buffers: shared hit=12
Planning Time: 0.161 ms
Execution Time: 3.838 ms
```
