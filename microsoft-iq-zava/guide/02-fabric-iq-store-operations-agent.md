# Lab 02: Find Stores at Risk with a Fabric IQ Store Operations Agent

**Estimated time: 35 Minutes**

## Introduction

Your Store 104 brief describes one freezer. Now you need the wider picture: which stores need attention today, and what do the numbers show?

**Fabric IQ** gives agents your business data in business terms. It uses an **ontology**, which describes things such as stores, products and freezers, and how they relate. The agent can then ask about a store without knowing table names.

In this lab, you will load Zava data into Microsoft Fabric, review the ontology, and connect it to a store operations agent in Microsoft Foundry.

## Objectives

- Create a Fabric workspace on your lab capacity.
- Run a prepared notebook that loads the data and creates the ontology.
- Build the **Zava-Store-Operations** agent and connect it to the ontology.
- Check the agent's answers against known facts.

## Exercise 1: Prepare the Business Data in Microsoft Fabric

### Task 1: Create a Workspace

1. On the lab virtual machine, open **Microsoft Edge** and go to the following URL:

   ```
   https://app.fabric.microsoft.com
   ```

2. Sign in with the following credentials if you are asked:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

3. In the left navigation, select **Workspaces (1)**, and then select **+ New workspace (2)**.

4. In **Name**, enter `Zava-Store-Operations-` followed by your deployment ID: <inject key="DeploymentID" enableCopy="false"/>.

5. Expand **Advanced**.

6. Under the workspace type, select **Fabric (1)** or **Fabric capacity (1)**. In **Capacity**, select <inject key="FabricCapacityName" enableCopy="true"/> **(2)**.

7. Select **Apply**.

   [Screenshot: New workspace with the Fabric capacity selected]

   > **Note:** If the capacity is not in the list, wait two minutes and refresh the page. Do not start a Fabric trial.

### Task 2: Run the Setup Notebook

1. In your workspace, select **Import (1)** > **Notebook (2)** > **From this computer (3)**.

2. Select **Upload**, go to `C:\LabFiles\Lab 2`, select **Zava_Fabric_Setup.ipynb**, and then select **Open**.

3. When the import finishes, open the notebook from the workspace list.

4. Select **Run all**.

   [Screenshot: Setup notebook running]

5. Wait until the last cell shows **Setup finished**. This can take about 10 minutes, including the time that Fabric needs to start.

   > **Note:** While you wait, read the notes in the notebook. It creates a lakehouse, loads eight tables and creates the **ZavaStoreOntology** ontology. If a cell fails, select **Run all** again. Running it twice is safe.

### Task 3: Review the Ontology

1. Return to your workspace and open **ZavaStoreOntology**.

   [Screenshot: Workspace list with the lakehouse, notebook and ontology]

2. Find the **Store**, **FreezerUnit** and **FreezerReading** entity types.

3. Select **Store** and look at its relationships. For example, a store **operates** freezer units, and a freezer unit has **recorded** readings.

   [Screenshot: Store entity type and its relationships]

   > **Note:** These names help the agent connect a question such as "Which freezers are too warm?" to the right data.

## Exercise 2: Build the Store Operations Agent

### Task 1: Create the Agent

1. On the lab virtual machine, open **Microsoft Edge** and go to the following URL:

   ```
   https://ai.azure.com
   ```

2. Sign in with the following credentials if you are asked:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

3. Confirm that the **New Foundry** toggle is on.

4. In the project selector, confirm that your project <inject key="FoundryProjectName" enableCopy="true"/> is selected.

5. In the top menu, select **Build (1)**, and then select **Agents (2)**.

6. Select the arrow next to **New agent (1)**, and then select **Build an agent (2)**.

7. In **Agent name (1)**, enter the following name. If an interaction or harness option is shown, keep the default. Then select **Create (2)**.

   ```
   Zava-Store-Operations
   ```

8. In **Model**, select **zava-chat**.

   [Screenshot: New agent with the zava-chat model]

9. In **Instructions**, enter the following text:

   ```
   You are the store operations assistant for Zava Retail.
   
   For any question about stores, stock, freezers, sales or incidents, use the Fabric IQ tool. Do not answer from memory.
   
   Rules:
   - Give the store ID and name, and the numbers that support your answer.
   - State the time period you used.
   - Put food safety problems first, then empty shelves, then falling sales.
   - If the data does not answer the question, say so. Do not guess.
   - Do not decide what to do with stock. Say that company policy must be checked.
   ```

### Task 2: Connect the Agent to the Ontology

1. In the **Tools** section, select **Add (1)**, and then select **Browse all tools (2)**.

2. On the **Configured** tab, select **Fabric IQ (OneLake Catalog) (1)**, and then select **Add tool (2)**.

3. In the **OneLake Catalog**, search for the following item:

   ```
   ZavaStoreOntology
   ```

4. Select the ontology in your own workspace, **Zava-Store-Operations-**<inject key="DeploymentID" enableCopy="false"/> **(1)**, and then select **Add (2)**.

   [Screenshot: OneLake Catalog with ZavaStoreOntology selected]

   > **Note:** If you are asked how to sign in, use the option that signs in as the current user. The agent then sees only the data that you can see. If the ontology is not listed, wait a few minutes and search again.

5. Confirm that **Fabric IQ** appears under **Tools**, and then select **Save**.

   [Screenshot: Agent with the Fabric IQ tool]

## Exercise 3: Find the Stores at Risk

### Task 1: Ask About Freezers

1. In the chat pane, enter the following prompt and send it.

   ```
   Which freezers were warmer than -18 C in the latest 48 hours of readings? Show the store, the unit, the number of readings above the limit and the highest temperature.
   ```

   > **Note:** If you are asked to approve a tool call, check that it is for your ontology, and then approve it.

2. Compare the answer with the following facts:

   | Unit | What the data shows |
   | --- | --- |
   | F104-02, Store 104 (Zava Riverside) | 14 hourly readings above -18 C. Highest: -5.5 C. Still warming up. |
   | F107-01, Store 107 (Zava Hillcrest) | One short door opening. The temperature recovered. |

   [Screenshot: Freezer answer from the agent]

### Task 2: Rank the Stores

1. Enter the following prompt and send it.

   ```
   Which stores need attention today? Use freezer readings, open incidents, stock levels and the sales trend for the last four weeks. Explain the reason for each store.
   ```

2. Confirm that the answer includes these points:

   | Store | Why it needs attention |
   | --- | --- |
   | S104 Zava Riverside | Warm freezer with stock inside, two open incidents, and low milk and spinach |
   | S110 Zava Northgate | No milk or sourdough, a late supplier delivery, and falling sales |
   | S107 Zava Hillcrest | Watch only: the freezer recovered |

3. Enter the following prompt and send it. You will use this answer in the next labs.

   ```
   List every product stored in freezer unit F104-02, with the lot number and the quantity.
   ```

4. Confirm that the agent lists four products: mixed vegetables (lot NF-2231), garden peas, fish fillets and chicken bites.

### Task 3: Test a Limit

1. Enter the following prompt and send it.

   ```
   Can we still sell the stock in freezer F104-02?
   ```

2. Confirm that the agent reports the temperatures but does not decide. The sales rule is in company policy, not in this data.

3. If the agent makes the decision itself, make the last rule in **Instructions** stronger, select **Save** and test again in a new chat.

   > **Note:** You will build an agent that can answer this question in Lab 03.

## Summary

In this lab, you created a Fabric workspace, loaded the store data and reviewed an ontology that describes the business. You then built the **Zava-Store-Operations** agent, connected it through Fabric IQ, and found the stores that need attention.

You have successfully completed the lab. Click **Next** at the bottom of the page to proceed with Lab 03.
