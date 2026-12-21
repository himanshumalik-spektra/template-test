# Contoso Legal – Postgres-powered research agent on Azure HorizonDB (lab files)

Lab files for **Create advanced Postgres-powered agentic apps with Azure HorizonDB**
(course: Build cloud-native AI apps and agents).

| Folder / file | What it is |
|---|---|
| `infra/deploy-horizondb-lab.bicep` | HorizonDB cluster (2 nodes, HA), parameter group, client-IP firewall rule, Microsoft Foundry resource and project, gpt-5.4 and text-embedding-3-small deployments |
| `infra/deploy-lab.ps1` | Deploys the template and applies the parameter group to the pool |
| `infra/write-env.ps1` | Writes `src/.env` and a saved VS Code PostgreSQL connection |
| `data/cases.csv` | 377 Washington State court opinions with their citations |
| `src/01_prepare_database.py` | Extensions and the azure_ai model registry (lab-chat, lab-embedding) |
| `src/02_load_cases.py` | Loads the cases with COPY and jsonb |
| `src/03_build_ai_pipeline.py` | AI pipeline: chunk + embed, enrichment and checks |
| `src/04_build_citation_graph.py` | Apache AGE citation graph through an AI pipeline graph sink |
| `src/05_build_search_indexes.py` | BM25 (pg_textsearch) and DiskANN (pg_diskann) indexes |
| `src/research_tools.py` | The five agent tools |
| `src/06_test_tools.py` | Calls each tool directly |
| `src/counsel_agent.py`, `src/07_run_agent.py` | The agent (Microsoft Agent Framework) |
| `src/memory_store.py`, `src/08_agent_memory.py` | Mem0 long-term memory in HorizonDB |
| `src/app.py` | Gradio web app with tool trace and memory panels |
| `sql/explore-horizondb.sql` | Queries for the VS Code PostgreSQL extension |

Quick start (PowerShell 7). The scripts deploy into an EXISTING resource group (cloud slice): they never create or delete one.

```powershell
cd infra
./deploy-lab.ps1 -ResourceGroup Cloud-Native
./write-env.ps1 -ResourceGroup Cloud-Native
cd ../src
python -m venv .venv; .\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
python 01_prepare_database.py
```

Adapted from [microsoft/ignite26-LAB692](https://github.com/microsoft/ignite26-LAB692) (MIT license).
The dataset comes from the same repository. The cloud slice removes the resources when the lab ends.
