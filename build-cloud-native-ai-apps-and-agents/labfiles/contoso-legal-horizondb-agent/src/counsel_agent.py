"""Builds the Contoso Legal research agent with Microsoft Agent Framework.

OpenAIChatClient talks to your Azure OpenAI deployment in Microsoft Foundry when you
pass azure_endpoint. `model` is the DEPLOYMENT name (for example gpt-5.4).
as_agent() wraps the client in an agent loop: it sends the instructions and the tool
schemas to the model, runs any tool the model asks for, feeds the result back, and
repeats until the model writes its final answer.
"""
from agent_framework.openai import OpenAIChatClient

from lab_config import AZURE_OPENAI_DEPLOYMENT, AZURE_OPENAI_ENDPOINT, AZURE_OPENAI_KEY
from research_tools import ALL_TOOLS

BASE_INSTRUCTIONS = (
    "You are CaseCounsel, the AI research associate of Contoso Legal, a Seattle law firm. "
    "You analyze Washington State case law. Run every tool only once."
)

FULL_INSTRUCTIONS = (
    "You are CaseCounsel, the AI research associate of Contoso Legal, a Seattle law firm. "
    "You analyze Washington State case law.\n\n"
    "For a legal question, run these tools in order, each AT MOST ONCE:\n"
    "1. keyword_case_search - BM25 full-text search for canonical cases\n"
    "2. semantic_case_search - DiskANN vector search for factually similar cases\n"
    "3. precedent_graph_search - citation graph traversal; pass the union of the ids from 1 and 2\n"
    "4. case_analyst_extract - pass the RELATED_CASE_IDS from step 3\n"
    "5. get_weather_evidence - run it last, only when the question involves weather, flooding, "
    "storms, precipitation, drainage or water damage\n\n"
    "Then write a structured analysis with these sections:\n"
    "- **Key Takeaway:** the principal legal rule\n"
    "- **Key Cases in this Line of Authority:** case name, citation and year\n"
    "- **Holdings Extracted** and **Statutes Extracted:** each with the case it is from\n"
    "- **Weather Evidence:** only if you retrieved it\n"
    "Only cite cases that the tools returned. This is research support, not legal advice."
)


def build_agent(tool_count: int = 5, memory_block: str | None = None):
    """Create the agent with the first `tool_count` tools (1-5).

    as_agent() snapshots the tools list, so you build a new agent whenever the tools
    or the memory block change.
    """
    if not 1 <= tool_count <= len(ALL_TOOLS):
        raise ValueError("tool_count must be between 1 and 5")
    instructions = FULL_INSTRUCTIONS if tool_count == 5 else BASE_INSTRUCTIONS
    if memory_block is not None:
        instructions = (
            instructions
            + "\n\n## Long-term memory about this user (from earlier conversations)\n"
            + memory_block
            + "\nUse these memories to personalize the answer and skip questions you already "
              "know the answer to. Don't run tools for a message that has no legal question."
        )
    client = OpenAIChatClient(
        model=AZURE_OPENAI_DEPLOYMENT,
        azure_endpoint=AZURE_OPENAI_ENDPOINT,
        api_key=AZURE_OPENAI_KEY,
    )
    return client.as_agent(instructions=instructions, tools=ALL_TOOLS[:tool_count])
