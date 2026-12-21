"""Exercise 5, Task 1: call each research tool directly, without an agent.

This proves every retrieval path works before a model starts choosing the tools:
BM25 keywords -> DiskANN semantic search -> union of IDs -> citation graph ->
in-database extraction -> external weather evidence.
"""
import json
import re

from lab_config import banner
from research_tools import (
    case_analyst_extract, get_weather_evidence, keyword_case_search,
    precedent_graph_search, semantic_case_search,
)


def parse_ids(tool_output: str) -> list[int]:
    """Rows from tools 1 and 2 start with '<case_id> | ...'."""
    return [int(m.group(1)) for line in tool_output.splitlines()
            if (m := re.match(r"^(\d+)\s+\|", line))]


banner("Tool 1 - keyword_case_search (BM25)")
# 'surface water'~3 = the two words within 3 tokens of each other
kw = keyword_case_search(
    "'surface water'~3 AND (drainage OR stormwater)",
    court_level="Washington Supreme Court",
    min_year=1900,
)
print(kw)

banner("Tool 2 - semantic_case_search (DiskANN with filtering)")
sem = semantic_case_search(
    "My client's property keeps flooding after the city redid the drainage on the road.",
    court_level="Both",
    min_year=1900,
)
print(sem)

banner("Union of the case IDs from tools 1 and 2")
input_ids = sorted(set(parse_ids(kw)) | set(parse_ids(sem)))
print(f"Tool 1 IDs: {parse_ids(kw)}")
print(f"Tool 2 IDs: {parse_ids(sem)}")
print(f"Union     : {input_ids}")

banner("Tool 3 - precedent_graph_search (Apache AGE)")
graph_out = precedent_graph_search(input_case_ids=input_ids)
print(graph_out)

banner("Tool 4 - case_analyst_extract (azure_ai.extract) on the top 2 related cases")
related = re.search(r"RELATED_CASE_IDS:\s*([\d,\s]+)", graph_out)
top_ids = [int(x) for x in related.group(1).split(",")[:2]] if related else input_ids[:2]
briefs = case_analyst_extract(case_ids=top_ids)
print(briefs[:2500])

banner("Tool 5 - get_weather_evidence (Open-Meteo archive)")
weather = get_weather_evidence(latitude=47.6062, longitude=-122.3321,
                               start_date="2024-02-01", end_date="2024-02-29")
if weather.startswith("WEATHER_EVIDENCE_JSON:"):
    data = json.loads(weather.split(":", 1)[1])
    print(f"Seattle, February 2024: {data['total_precipitation_mm']} mm of rain on "
          f"{data['days_with_rain']} of {data['total_days']} days")
else:
    print(weather)

print("\nDone. All five tools answered. Next: python 07_run_agent.py --tools 2")
