"""Exercise 6, Task 1: give the agent long-term memory with Mem0 in HorizonDB.

Run the four turns one at a time. Each run is a NEW Python process, so anything the
agent recalls in a later turn came from HorizonDB, not from the program's memory.

  python 08_agent_memory.py --turn 1
  python 08_agent_memory.py --turn 2
  python 08_agent_memory.py --turn 3
  python 08_agent_memory.py --turn 4
  python 08_agent_memory.py --reset      (deletes this user's memories)

Each turn: retrieve memories -> build the agent with them -> run -> save new memories.
"""
import argparse
import asyncio

from counsel_agent import build_agent
from lab_config import banner
from memory_store import create_memory, format_memories, save_turn, search_memories

USER_ID = "attorney-priya"

TURNS = {
    1: ("Hi, I'm Priya, an attorney at Contoso Legal. My client owns a house in the "
        "Queen Anne neighborhood of Seattle, Washington. Please remember those details. "
        "No legal question yet."),
    2: ("After a heavy storm in February 2024, my client's yard floods every time it rains. "
        "Right after the storm, the city regraded the road. Does my client have a claim?"),
    3: "Given what you found, what evidence should I start collecting?",
    4: ("Remind me: what neighborhood is my client's property in, and in which month "
        "was the storm we discussed?"),
}


async def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--turn", type=int, choices=sorted(TURNS))
    parser.add_argument("--reset", action="store_true")
    args = parser.parse_args()

    memory = create_memory()
    if args.reset:
        memory.delete_all(user_id=USER_ID)
        print(f"Deleted all memories for {USER_ID}.")
        return
    if not args.turn:
        parser.error("pass --turn 1, 2, 3 or 4 (or --reset)")

    question = TURNS[args.turn]
    banner(f"Turn {args.turn} - user {USER_ID}")
    print(question)

    retrieved = search_memories(memory, question, USER_ID)
    print("\n--- Memories retrieved from HorizonDB for this turn ---")
    print(format_memories(retrieved))

    agent = build_agent(tool_count=5, memory_block=format_memories(retrieved))
    print("\n// Tools the agent called //")
    result = await agent.run(question)

    new_facts = save_turn(memory, question, result.text, USER_ID)
    print("\n--- New memories saved to HorizonDB ---")
    for fact in new_facts or ["(none)"]:
        print(f"+ {fact}")

    banner("Agent response")
    print(result.text)


if __name__ == "__main__":
    asyncio.run(main())
