# IMDb SQL Analytics Project

SQL analysis of IMDb's public dataset using MySQL — window functions, recursive CTEs, self-joins, and query optimization.

## What this does

Loads IMDb's public movie/cast/crew data into MySQL, then runs 7 analytical queries to surface rating trends, director performance, actor collaboration patterns, and genre trends over time.

## Stack

- **Python** (pandas, SQLAlchemy) — downloads and loads IMDb's raw TSV datasets into MySQL
- **MySQL 8.0** — all analysis done in pure SQL, no pandas/dataframes for the analytical layer

## Dataset

IMDb's official non-commercial datasets ([datasets.imdbws.com](https://datasets.imdbws.com)), filtered to movies with 1,000+ votes (~11M raw title rows → ~49K movies).

| Table | Rows | Description |
|---|---|---|
| `movies` | 48,912 | Movies + ratings |
| `title_crew` | 48,912 | Directors/writers per movie |
| `title_principals` | 522,501 | Cast/crew credits with billing order |
| `name_basics` | 201,376 | People (actors, directors) |

## Queries

| # | What it answers | Technique |
|---|---|---|
| Q1 | Top 10 movies per decade, vote-weighted | CTE + `RANK()` |
| Q2 | Highest-rated director per decade | CTE chain + `RANK()` |
| Q3 | A director's rating trend across their career | `AVG() OVER()` window function |
| Q4 | Lead actor pairs who've co-starred 3+ times | Self-join |
| Q5 | Genre rating/volume trends over time | Recursive CTE + `SUBSTRING_INDEX` |
| Q6 | 2-hop director → actor → director network | Recursive CTE |
| Q7 | Index impact on query performance | `EXPLAIN ANALYZE` + `CREATE INDEX` |

## Files

- `load_imdb_data.py` — downloads IMDb data, filters it, loads it into MySQL
- `queries.sql` — all 7 analytical queries
- `IMDb SQL Project Documentation.docx` — full write-up with code, notes, and results

## Setup

```bash
pip install pymysql pandas sqlalchemy
mysql -u root -e "CREATE DATABASE imdb_project;"
python load_imdb_data.py
mysql -u root imdb_project < queries.sql
```

## Notes

- Self-joins in Q4/Q6 are restricted to top-3 billed actors per movie — the full 522K-row self-join wasn't practical on limited hardware, so the query is scoped to lead cast instead of the entire crew list.
- Indexes added on all join/filter columns (`tconst`, `nconst`, `startyear`).
