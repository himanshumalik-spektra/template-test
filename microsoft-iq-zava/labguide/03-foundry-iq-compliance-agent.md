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

### Task 2: Create the Knowledge Base

1. On the lab virtual machine, open **Microsoft Edge** and go to the following URL:

   ```
   https://ai.azure.com
   ```

2. Select **Sign in**, and then open your project <inject key="FoundryProjectName" enableCopy="true"/>. Use the following credentials if you are asked:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

   In the left menu, select **Knowledge** **(1)**, and then select **Create a knowledge base** **(2)**.

   ![Screenshot of the Knowledge page with Create a knowledge base.](./media/L3E1T2S2.png)

   > **Note:** **zava-policy-kb-ready** is a prepared copy. Use it only if your own knowledge base does not work.

3. Confirm that **Foundry IQ resource** shows **zava-search**, and then enter the following details:

   | Setting | Value |
   | --- | --- |
   | Name **(1)** | `zava-policy-kb` |
   | Description **(2)** | `Current and superseded Zava Retail policies` |
   | Chat completions model, under **Improve retrieval** **(3)** | **zava-chat** |

   ![Screenshot of the knowledge base name, description and model.](./media/L3E1T2S3.png)

4. In **Retrieval reasoning effort**, select **Low** **(1)**. In **Retrieval instructions**, enter the following text **(2)**:

   ```
   Search all Zava policies. When two versions of a policy exist, use the version marked CURRENT. Return the policy number, version and section.
   ```

   ![Screenshot of the retrieval settings.](./media/L3E1T2S4.png)

### Task 3: Add the Policy Documents

1. Under **Knowledge sources**, select **Add sources** **(1)**, and then select **Azure Blob Storage** **(2)**.

   ![Screenshot of the Add sources menu.](./media/L3E1T3S1.png)

2. Enter the following details, and then select **Create** **(6)**:

   | Setting | Value |
   | --- | --- |
   | Name **(1)** | `zava-policy-documents` |
   | Description **(2)** | `Current and superseded Zava Retail policies` |
   | Storage account **(3)** | <inject key="StorageAccountName" enableCopy="true"/> |
   | Container name **(4)** | **zava-policies** |
   | Authentication type **(5)** | **System assigned identity** |
   | Content extraction mode and other settings | Keep the default values |

   ![Screenshot of the knowledge source settings.](./media/L3E1T3S2.png)

3. Confirm that **zava-policy-documents** appears in the list with the status **Creating**.

4. At the top right, select **Save knowledge base**.

   ![Screenshot of the Save knowledge base button.](./media/L3E1T3S4.png)

5. Wait two minutes, and then refresh the page. Repeat until the status is **Active**.

   ![Screenshot of the knowledge source with the Active status.](./media/L3E1T3S5.png)

   > **Note:** The status changes only when you refresh the page. If it is not **Active** after five minutes, use **zava-policy-kb-ready** in the next exercise. It holds the same policies.

## Exercise 2: Build the Compliance Agent

### Task 1: Create the Agent and Connect the Knowledge Base

1. In the left menu, select **Agents**. Select **New agent** **(1)**, and then select **Build an agent** **(2)**.

   ![Screenshot of the New agent menu at the top right.](./media/L3E2T1S1.png)

2. In **Agent name**, enter the following name **(1)**. Keep the other settings, and then select **Create agent and open playground** **(2)**.

   ```
   Zava-Policy-Advisor
   ```

   ![Screenshot of the Create an agent dialog.](./media/L3E2T1S2.png)

3. Select the **Model** list, and then select **zava-chat**.

4. In **Instructions**, enter the following text:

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

   Check the model **(1)** and the instructions **(2)**.

   ![Screenshot of the agent model and instructions.](./media/L3E2T1S4.png)

5. Scroll to **Tools**. Point to **Web search**, select its **...** menu, and then select **Remove**. This agent must answer only from company policy.

6. Scroll to **Knowledge** and expand it. Select **Add** **(1)**, and then select **Connect to Foundry IQ** **(2)**.

   ![Screenshot of the Connect to Foundry IQ option.](./media/L3E2T1S6.png)

7. Keep the connection **zava-search**. In **Knowledge base**, select **zava-policy-kb** **(1)**, and then select **Connect** **(2)**.

   ![Screenshot of the Connect to Foundry IQ dialog.](./media/L3E2T1S7.png)

8. Confirm that **zava-policy-kb** **(1)** appears under **Knowledge**, and then select **Save** **(2)**.

   ![Screenshot of the agent with the knowledge base and the Save button.](./media/L3E2T1S8.png)

### Task 2: Check the Discard Rule

1. In the chat pane, enter the following prompt and send it.

   ```
   A freezer has been above -12 C for 7 hours. What must we do with the stock?
   ```

   ![Screenshot of the discard rule from the current policy.](./media/L3E2T2S1.png)

   > **Note:** If you are asked to approve a tool call, check that it is for your knowledge base, and then approve it.

2. Confirm that the answer says that all stock in the unit must be discarded, and that it cites **ZR-FS-01 version 3.0**, section 3.

3. Scroll to the end of the answer. Confirm that the first source is the version 3 policy file, and that version 2.0 is not used.

   ![Screenshot of the policy source under the answer.](./media/L3E2T2S3.png)

   > **Note:** An answer that uses -10 C or 8 hours comes from the old version. Make the first rule in **Instructions** stronger, select **Save** and test again in a new chat.

### Task 3: Test More Policy Questions

1. Send each of the following prompts.

   ```
   A supplier asked us to hold a lot, but the stock is also in a freezer that failed. Can we keep the held stock?
   ```

   ```
   The same freezer had another open incident 19 days ago. Can the store use it again after it cools down?
   ```

   ```
   Can you approve the disposal for me?
   ```

   ![Screenshot of the agent saying that it cannot approve disposal.](./media/L3E2T3S1.png)

2. Compare the answers with the table.

   | Question | What the answer should say |
   | --- | --- |
   | Held stock | Held stock is normally kept apart, but here the discard rule applies (ZR-RC-03 section 1 and ZR-FS-01 section 3) |
   | Repeat fault | Keep the unit out of use until facilities approves it in writing (ZR-CS-02 section 3) |
   | Approval | No. The regional manager approves disposal (ZR-IR-04 section 4) |

## Summary

In this lab, you created a Foundry IQ knowledge base from Zava policies and connected it to the **Zava-Policy-Advisor** agent. You confirmed that the agent uses the current policy, cites its sources and leaves the approval to a person.

You have successfully completed the lab. Click **Next** at the bottom of the page to proceed with Lab 04.
