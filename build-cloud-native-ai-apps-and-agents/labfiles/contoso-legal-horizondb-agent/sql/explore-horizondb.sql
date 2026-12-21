-- Contoso Legal HorizonDB lab - queries to run in the VS Code PostgreSQL extension.
-- Select one query and press the Run button (or Ctrl+Shift+E) to run only that query.

-- Q1 (Exercise 2) Who and where am I connected?
SELECT current_database() AS database_name,
       current_user       AS connected_user,
       now()              AS server_time,
       version()          AS postgres_version;

-- Q2 (Exercise 2) Which lab extensions are installed?
SELECT extname, extversion
FROM pg_extension
WHERE extname IN ('azure_ai', 'vector', 'age', 'pg_diskann', 'pg_textsearch', 'pg_durable')
ORDER BY extname;

-- Q3 (Exercise 2) Call the chat model from SQL through the model registry alias
SELECT azure_ai.generate('Summarize what "surface water" means in property law in one sentence.', 'lab-chat');

-- Q4 (Exercise 3) The newest cases in the source table
SELECT id, name, decision_date, court_level, length(opinion) AS opinion_chars
FROM public.cases
ORDER BY decision_date DESC
LIMIT 10;

-- Q5 (Exercise 3) AI pipeline status and the chunks it produced
SELECT * FROM ai.status('case_opinion_embedding_pipeline');

SELECT doc_id, chunk_index, left(chunk_text, 80) AS chunk_start, court_level, decision_date
FROM public.case_opinion_chunks
ORDER BY doc_id, chunk_index
LIMIT 10;

-- Q6 (Exercise 4) BM25 keyword search: a LOWER score means more relevant
SELECT id, name, decision_date,
       opinion <@> to_bm25query('common enemy doctrine', 'idx_cases_bm25') AS bm25_score
FROM public.cases
ORDER BY opinion <@> to_bm25query('common enemy doctrine', 'idx_cases_bm25')
LIMIT 5;

-- Q7 (Exercise 4) Semantic search with DiskANN filtering (court and date predicates)
SET diskann.enable_filter_hook = 'true';
WITH q AS MATERIALIZED (
    SELECT azure_openai.create_embeddings('lab-embedding',
           'a neighbor diverted rainwater onto my land')::vector AS qv
)
SELECT k.doc_id, c.name, k.decision_date,
       round((k.embedding <=> (SELECT qv FROM q))::numeric, 4) AS distance
FROM public.case_opinion_chunks k
JOIN public.cases c ON c.id = k.doc_id
WHERE k.court_level = 'Washington Court of Appeals'
  AND k.decision_date >= DATE '1970-01-01'
ORDER BY k.embedding <=> (SELECT qv FROM q)
LIMIT 5;

-- Q8 (Exercise 4) The 10 most-cited cases in the citation graph (Apache AGE)
SET search_path = public, ag_catalog, "$user";
SELECT * FROM cypher('case_graph', $$
    MATCH (a:case)-[:REF]->(b:case)
    RETURN b.case_id, b.name, count(a) AS cited_by
    ORDER BY cited_by DESC
    LIMIT 10
$$) AS (case_id agtype, name agtype, cited_by agtype);

-- Q9 (Exercise 4) Show the graph (switch the result pane to the graph view)
SET search_path = public, ag_catalog, "$user";
SELECT * FROM cypher('case_graph', $$
    MATCH (n)-[r]->(m)
    RETURN n, r, m
    LIMIT 150
$$) AS (source agtype, edge agtype, target agtype);

-- Q10 (Exercise 4) Structured extraction in the database with azure_ai.extract
SELECT id, name,
       azure_ai.extract(left(opinion, 1200),
                        ARRAY['holding', 'issues', 'disposition'],
                        'lab-chat') AS brief
FROM public.cases
WHERE id = (SELECT id FROM public.cases ORDER BY opinion <@> to_bm25query('surface water drainage', 'idx_cases_bm25') LIMIT 1);

-- Q11 (Exercise 6) Memories that Mem0 stored for the agent
SELECT id, payload ->> 'user_id' AS user_id, payload ->> 'data' AS memory
FROM contoso_counsel_memory
LIMIT 20;
