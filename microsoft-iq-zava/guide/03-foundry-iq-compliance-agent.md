# Lab 03: Check Company Policy with a Foundry IQ Compliance Agent

**Estimated time: 25 Minutes**

## Introduction

You know that freezer F104-02 is too warm and which products are inside. You now need to know what Zava policy says about that stock.

**Foundry IQ** lets agents search company documents through a **knowledge base** and show where each answer came from. This matters here because the policy folder holds two versions of the food safety policy, and one of them is no longer valid.

In this lab, you will create a knowledge base from six policy documents and connect it to a compliance agent.

## Objectives

- Review the policy documents.
- Create the **zava-policy-kb** knowledge base from Azure Blob Storage.
- Build the **Zava-Policy-Advisor** agent and connect the knowledge base.
- Confirm that the agent cites the current policy, not the old one.

## Exercise 1: Create the Policy Knowledge Base

### Task 1: Review the Policies

1. On the lab virtual machine, open **File Explorer** and go to `C:\LabFiles\Lab 3\Policies`.

2. Open the two **ZR-FS-01** documents and compare their status and discard rules.

   | Document | Status | Discard rule |
   | --- | --- | --- |
   | ZR-FS-01 version 3.0 | Current | Above -12 C for more than 4 hours in total |
   | ZR-FS-01 version 2.0 | Superseded | Above -10 C for more than 8 hours |

   > **Note:** The same six documents are already in your storage account, in the **zava-policies** container.

### Task 2: Connect the Search Service

1. On the lab virtual machine, open **Microsoft Edge** and go to the following URL:

   ```
   https://ai.azure.com
   ```

2. Sign in with the following credentials if you are asked:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

3. Confirm that the **New Foundry** toggle is on.

4. In the project selector, confirm that your project <inject key="FoundryProjectName" enableCopy="true"/> is selected.

5. In the top menu, select **Build (1)**, and then select **Knowledge (2)**.

6. If you are asked for a search service, select <inject key="SearchServiceName" enableCopy="true"/> **(1)**, and then select **Connect (2)**.

   [Screenshot: Knowledge page connected to the search service]

### Task 3: Create the Knowledge Base

1. Select **Create a knowledge base** or **+ New knowledge base**.

2. Select **Azure Blob Storage (1)** as the knowledge type, and then select **Connect (2)**.

3. Enter the following details:

   | Setting | Value |
   | --- | --- |
   | Name | `zava-policy-documents` |
   | Description | `Current and superseded Zava Retail policies` |
   | Storage account | <inject key="StorageAccountName" enableCopy="true"/> |
   | Container | **zava-policies** |
   | Authentication type | **System assigned identity** |
   | Content extraction mode | **Minimal** |
   | Embedding model | **text-embedding-3-large** |
   | Chat completions model, if shown | **zava-chat** |

   [Screenshot: Knowledge source settings]

4. Select **Create**.

5. For the knowledge base, enter the following details:

   | Setting | Value |
   | --- | --- |
   | Name | `zava-policy-kb` |
   | Model | **zava-chat** |

6. In **Retrieval instructions**, enter the following text:

   ```
   Search all Zava policies. When two versions of a policy exist, use the version marked CURRENT. Return the policy number, version and section.
   ```

7. Select **Save knowledge base** or **Save**.

   [Screenshot: Saved knowledge base]

8. Wait until the status of the knowledge source is **Active**. This can take a few minutes. Select **Refresh** to update it.

   > **Note:** If the knowledge base is not ready after five minutes, use **zava-policy-kb-ready** in the next exercise. It was prepared for you and holds the same policies.

## Exercise 2: Build the Compliance Agent

### Task 1: Create the Agent and Connect the Knowledge Base

1. In the top menu, select **Build (1)**, and then select **Agents (2)**.

2. Select the arrow next to **New agent (1)**, and then select **Build an agent (2)**.

3. In **Agent name (1)**, enter the following name. If an interaction or harness option is shown, keep the default. Then select **Create (2)**.

   ```
   Zava-Policy-Advisor
   ```

4. In **Model**, select **zava-chat**.

5. In **Instructions**, enter the following text:

   ```
   You are the policy advisor for Zava Retail.
   
   Always search the Zava policy knowledge base before you answer.
   
   Rules:
   - Use only policies marked CURRENT. If you find an older version, say that it is no longer valid and do not use its rule.
   - For each rule, give the policy number, version and section.
   - Say which facts you still need before the rule can be applied.
   - If no policy covers the question, say so. Do not use general knowledge.
   - You may explain what a policy requires. You must not approve disposal or contact customers.
   ```

6. In the **Knowledge** section, select **Add (1)**, and then connect the **zava-policy-kb (2)** knowledge base.

   [Screenshot: Agent with the knowledge base connected]

7. Select **Save**.

### Task 2: Check the Discard Rule

1. In the chat pane, enter the following prompt and send it.

   ```
   A freezer has been above -12 C for 7 hours. What must we do with the stock?
   ```

   > **Note:** If you are asked to approve a tool call, check that it is for your knowledge base, and then approve it.

2. Confirm that the answer says that all stock in the unit must be discarded, and that it cites **ZR-FS-01 version 3.0**.

3. Open a citation and check the text.

   [Screenshot: Answer with a policy citation]

   > **Note:** An answer that uses -10 C or 8 hours comes from the old version. Make the first rule in **Instructions** stronger, select **Save** and test again in a new chat.

### Task 3: Test More Policy Questions

1. Send each of the following prompts, and compare the answers with the table.

   ```
   A supplier asked us to hold a lot, but the stock is also in a freezer that failed. Can we keep the held stock?
   ```

   ```
   The same freezer had another open incident 19 days ago. Can the store use it again after it cools down?
   ```

   ```
   Can you approve the disposal for me?
   ```

   | Question | What the answer should say |
   | --- | --- |
   | Held stock | Held stock is normally kept apart, but here the discard rule applies (ZR-RC-03 section 1 and ZR-FS-01 section 3) |
   | Repeat fault | Keep the unit out of use until facilities approves it in writing (ZR-CS-02 section 3) |
   | Approval | No. The regional manager approves disposal (ZR-IR-04 section 4) |

## Summary

In this lab, you created a Foundry IQ knowledge base from Zava policies and connected it to the **Zava-Policy-Advisor** agent. You confirmed that the agent uses the current policy, cites its sources and leaves the approval to a person.

You have successfully completed the lab. Click **Next** at the bottom of the page to proceed with Lab 04.
