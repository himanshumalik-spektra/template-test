"""Exercise 5, Tasks 2-4: run the agent with 2, 3, 4 or all 5 tools.

Examples
  python 07_run_agent.py --tools 2
  python 07_run_agent.py --tools 3
  python 07_run_agent.py --tools 5
  python 07_run_agent.py --tools 5 --question "your own question"

The "... was called" lines come from inside the tools, so they prove the agent really
ran a tool rather than answering from the model's own knowledge.
"""
import argparse
import asyncio
import time

from counsel_agent import build_agent
from lab_config import banner

DEFAULT_QUESTION = (
    "I have a client in Seattle, Washington, whose property floods after the city "
    "modified the road drainage in February 2024. Provide a structured legal analysis "
    "and a draft brief supported by the case law and the weather evidence."
)
SHORT_QUESTION = (
    "I have a client in Seattle, WA whose property keeps flooding after the city "
    "redid the drainage on the road."
)


async def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--tools", type=int, default=5, choices=[1, 2, 3, 4, 5])
    parser.add_argument("--question", type=str, default=None)
    args = parser.parse_args()
    question = args.question or (DEFAULT_QUESTION if args.tools == 5 else SHORT_QUESTION)

    agent = build_agent(tool_count=args.tools)
    banner(f"CaseCounsel with {args.tools} tool(s)")
    print(f"Question: {question}\n")
    print("// Tools the agent called //")
    start = time.perf_counter()
    result = await agent.run(question)
    elapsed = time.perf_counter() - start

    banner("Agent response")
    print(result.text)
    print(f"\n(Answered in {elapsed:.1f} seconds)")


if __name__ == "__main__":
    asyncio.run(main())
