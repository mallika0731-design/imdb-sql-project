-- ============================================================================
-- IMDb SQL Project — MySQL version (bug-free, fully self-contained)
-- Run against the 'imdb_project' database created by the Python loader
-- Tables: movies, title_crew, title_principals, name_basics
-- ============================================================================


-- ----------------------------------------------------------------------------
-- Q1. Top 10 movies per decade, by weighted rating
-- ----------------------------------------------------------------------------
WITH weighted AS (
    SELECT
        tconst,
        primarytitle,
        startyear,
        FLOOR(startyear / 10) * 10 AS decade,
        averagerating,
        numvotes,
        (numvotes / (numvotes + 5000.0)) * averagerating +
        (5000.0 / (numvotes + 5000.0)) * 6.9 AS weighted_score
    FROM movies
    WHERE startyear IS NOT NULL
),
ranked AS (
    SELECT
        *,
        RANK() OVER (PARTITION BY decade ORDER BY weighted_score DESC) AS rnk
    FROM weighted
)
SELECT decade, primarytitle, startyear, averagerating, numvotes,
       ROUND(weighted_score, 2) AS weighted_score
FROM ranked
WHERE rnk <= 10
ORDER BY decade, rnk;


-- ----------------------------------------------------------------------------
-- Q2. Highest-rated director per decade (min 2 films that decade)
-- ----------------------------------------------------------------------------
WITH director_movies AS (
    SELECT
        m.tconst,
        FLOOR(m.startyear / 10) * 10 AS decade,
        m.averagerating,
        c.directors
    FROM movies m
    JOIN title_crew c ON m.tconst = c.tconst
    WHERE c.directors IS NOT NULL
      AND c.directors NOT LIKE '%,%'
      AND m.startyear IS NOT NULL
),
director_stats AS (
    SELECT
        dm.decade,
        n.primaryname,
        AVG(dm.averagerating) AS avg_rating,
        COUNT(*) AS film_count
    FROM director_movies dm
    JOIN name_basics n ON dm.directors = n.nconst
    GROUP BY dm.decade, n.primaryname
    HAVING COUNT(*) >= 2
),
ranked_directors AS (
    SELECT
        *,
        RANK() OVER (PARTITION BY decade ORDER BY avg_rating DESC) AS rnk
    FROM director_stats
)
SELECT decade, primaryname, ROUND(avg_rating, 2) AS avg_rating, film_count
FROM ranked_directors
WHERE rnk = 1
ORDER BY decade;


-- ----------------------------------------------------------------------------
-- Q3. Running average rating over a director's career (chronological)
-- ----------------------------------------------------------------------------
WITH single_director_films AS (
    SELECT
        m.tconst,
        m.primarytitle,
        m.startyear,
        m.averagerating,
        c.directors AS nconst
    FROM movies m
    JOIN title_crew c ON m.tconst = c.tconst
    WHERE c.directors IS NOT NULL
      AND c.directors NOT LIKE '%,%'
      AND m.startyear IS NOT NULL
),
qualifying_directors AS (
    SELECT nconst
    FROM single_director_films
    GROUP BY nconst
    HAVING COUNT(*) >= 3
)
SELECT
    n.primaryname,
    f.primarytitle,
    f.startyear,
    f.averagerating,
    ROUND(
        AVG(f.averagerating) OVER (
            PARTITION BY f.nconst
            ORDER BY f.startyear
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ), 2
    ) AS running_avg_rating
FROM single_director_films f
JOIN qualifying_directors q ON f.nconst = q.nconst
JOIN name_basics n ON f.nconst = n.nconst
ORDER BY n.primaryname, f.startyear;


-- ----------------------------------------------------------------------------
-- Q4. Lead actor pairs who've co-starred together 3+ times
-- ----------------------------------------------------------------------------
SELECT
    n1.primaryname AS actor_1,
    n2.primaryname AS actor_2,
    COUNT(*) AS collaborations
FROM title_principals p1
JOIN title_principals p2
    ON p1.tconst = p2.tconst
    AND p1.nconst < p2.nconst
JOIN name_basics n1 ON p1.nconst = n1.nconst
JOIN name_basics n2 ON p2.nconst = n2.nconst
WHERE p1.category = 'actor'
  AND p2.category = 'actor'
  AND p1.ordering <= 3
  AND p2.ordering <= 3
GROUP BY n1.primaryname, n2.primaryname
HAVING COUNT(*) >= 3
ORDER BY collaborations DESC
LIMIT 50;



-- ----------------------------------------------------------------------------
-- Q5. Genre trends over time (avg rating + volume per genre per year)
-- ----------------------------------------------------------------------------
WITH RECURSIVE numbers AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM numbers WHERE n < 10
),
genre_split AS (
    SELECT
        m.tconst,
        m.startyear,
        m.averagerating,
        m.numvotes,
        TRIM(SUBSTRING_INDEX(SUBSTRING_INDEX(m.genres, ',', num.n), ',', -1)) AS genre
    FROM movies m
    JOIN numbers num
        ON num.n <= 1 + (LENGTH(m.genres) - LENGTH(REPLACE(m.genres, ',', '')))
    WHERE m.genres IS NOT NULL
      AND m.startyear IS NOT NULL
)
SELECT
    genre,
    startyear,
    ROUND(AVG(averagerating), 2) AS avg_rating,
    COUNT(*) AS movie_count,
    SUM(numvotes) AS total_votes
FROM genre_split
GROUP BY genre, startyear
ORDER BY genre, startyear;


-- ----------------------------------------------------------------------------
-- Q6. Recursive CTE: 2-hop lead-actor collaborator network
-- ----------------------------------------------------------------------------
WITH top_director AS (
    SELECT c.directors AS nconst
    FROM title_crew c
    JOIN title_principals p ON c.tconst = p.tconst
    WHERE c.directors IS NOT NULL
      AND c.directors NOT LIKE '%,%'
      AND p.category = 'actor'
      AND p.ordering <= 3
    GROUP BY c.directors
    ORDER BY COUNT(DISTINCT p.nconst) DESC
    LIMIT 1
),
network AS (
    SELECT
        p.nconst AS person,
        1 AS hop
    FROM title_crew c
    JOIN title_principals p ON c.tconst = p.tconst
    JOIN top_director td ON c.directors = td.nconst
    WHERE p.category = 'actor'
      AND p.ordering <= 3

    UNION

    SELECT
        p2.nconst AS person,
        2 AS hop
    FROM (
        SELECT p.nconst
        FROM title_crew c
        JOIN title_principals p ON c.tconst = p.tconst
        JOIN top_director td ON c.directors = td.nconst
        WHERE p.category = 'actor'
          AND p.ordering <= 3
    ) AS hop1_actors
    JOIN title_principals actor_credits
        ON hop1_actors.nconst = actor_credits.nconst
        AND actor_credits.category = 'actor'
        AND actor_credits.ordering <= 3
    JOIN title_principals p2
        ON actor_credits.tconst = p2.tconst
        AND p2.category = 'director'
)
SELECT DISTINCT
    (SELECT primaryname FROM name_basics WHERE nconst = (SELECT nconst FROM top_director)) AS start_director,
    n.primaryname AS connected_person,
    net.hop
FROM network net
JOIN name_basics n ON net.person = n.nconst
ORDER BY net.hop, n.primaryname;


-- ----------------------------------------------------------------------------
-- Q7. Query optimization pass
-- ----------------------------------------------------------------------------

-- Before: run this first and note the execution plan / timing
EXPLAIN ANALYZE
SELECT tconst, primarytitle, averagerating
FROM movies
WHERE startyear = 1999
ORDER BY averagerating DESC;

-- Add a composite index tailored to this query's filter + sort columns
CREATE INDEX idx_movies_year_rating
    ON movies (startyear, averagerating);

-- After: re-run and compare (should show index usage instead of a full scan)
EXPLAIN ANALYZE
SELECT tconst, primarytitle, averagerating
FROM movies
WHERE startyear = 1999
ORDER BY averagerating DESC;