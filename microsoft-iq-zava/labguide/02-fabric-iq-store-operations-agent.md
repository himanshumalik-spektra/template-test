# Lab 02: Find Stores at Risk with a Fabric IQ Store Operations Agent

**Estimated time: 40 Minutes**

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

2. If you are asked to sign in, enter your email **(1)**, and then select **Submit** **(2)**. Then enter your Temporary Access Pass.

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

   ![Screenshot of the Microsoft Fabric sign-in page.](./media/L2E1T1S2.png)

3. In the left navigation, select **Workspaces** **(1)**, and then select **+ New workspace** **(2)**.

   ![Screenshot of the Workspaces pane with New workspace.](./media/L2E1T1S3.png)

   > **Note:** Fabric shows short tips the first time you open a page. Close them as they appear.

4. In **Name**, enter `Zava-Store-Operations-` followed by your deployment ID: <inject key="DeploymentID" enableCopy="false"/>.

   ![Screenshot of the workspace name.](./media/L2E1T1S4.png)

5. Scroll to the workspace types under **Advanced**. Confirm that **Fabric** is selected.

   ![Screenshot of the Fabric workspace type.](./media/L2E1T1S5.png)

6. Under **Details**, confirm that your capacity <inject key="FabricCapacityName" enableCopy="true"/> **(1)** is selected, and then select **Apply** **(2)**.

   ![Screenshot of the Fabric capacity and the Apply button.](./media/L2E1T1S6.png)

   > **Note:** If the capacity is not in the list, wait two minutes and refresh the page. Do not start a Fabric trial.

### Task 2: Run the Setup Notebook

1. In your workspace, select **Import** **(1)**, **Notebook** **(2)**, and then **From this computer** **(3)**.

   ![Screenshot of the Import menu.](./media/L2E1T2S1.png)

2. In **Import status**, select **Upload**. Go to `C:\LabFiles\Lab 2`, select **Zava_Fabric_Setup.ipynb**, and then select **Open**.

   ![Screenshot of the Upload button in the Import status pane.](./media/L2E1T2S2.png)

3. When the import finishes, close the pane and select **Zava_Fabric_Setup** in the workspace list.

   ![Screenshot of the setup notebook in the workspace list.](./media/L2E1T2S3.png)

4. Select **Run all**.

   ![Screenshot of the Run all button.](./media/L2E1T2S4.png)

5. Scroll to the last cell and wait until it shows **Setup finished**. This takes about 5 to 10 minutes.

   ![Screenshot of the Setup finished message.](./media/L2E1T2S5.png)

   > **Note:** The notebook creates a lakehouse, loads eight tables and creates the **ZavaStoreOntology** ontology. A message that the graph is still loading is normal. If a cell fails, select **Run all** again. Running it twice is safe.

### Task 3: Review the Ontology

1. Return to your workspace and open **ZavaStoreOntology**.

2. If you see **Build a shared model of your business**, select **Get started**. Close the tips that follow.

   ![Screenshot of the ontology welcome message.](./media/L2E1T3S2.png)

3. Look at the **Entity types** list and the diagram. For example, a store operates freezer units, and each freezer unit has recorded readings. Then find **FreezerUnit** in the list.

   ![Screenshot of the ontology with the FreezerUnit entity type.](./media/L2E1T3S3.png)

4. Point to **FreezerUnit** and select the open icon next to it. Close any tips.

5. Select **Instances** **(1)**, and find unit **F104-02** **(2)**. This is the freezer from your brief, and these rows show that your data is loaded.

   ![Screenshot of the FreezerUnit instances with F104-02.](./media/L2E1T3S5.png)

   > **Note:** If there are no rows, wait two minutes and refresh the page. The names in the ontology help the agent connect a question such as "Which freezers are too warm?" to the right data.

## Exercise 2: Build the Store Operations Agent

### Task 1: Create the Agent

1. Open a new tab in **Microsoft Edge** and go to the following URL:

   ```
   https://ai.azure.com
   ```

2. Select **Sign in**. Use the following credentials if you are asked:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

   ![Screenshot of the Microsoft Foundry sign-in page.](./media/L2E2T1S2.png)

3. Under **All resources**, select your project <inject key="FoundryProjectName" enableCopy="true"/>. If you see a welcome message, select **Skip**.

   ![Screenshot of the project in the All resources list.](./media/L2E2T1S3.png)

4. In the left menu, select **Agents**.

   ![Screenshot of Agents in the left menu.](./media/L2E2T1S4.png)

5. If you see **You don't have permission to build agents in this project**, select **Assign me the Foundry User role**.

   ![Screenshot of the Assign me the Foundry User role button.](./media/L2E2T1S5.png)

6. Wait up to five minutes, and then refresh the page. Repeat until the page shows **Create your first agent**.

   ![Screenshot of the message that the Foundry User role was assigned.](./media/L2E2T1S6.png)

   > **Note:** You do this only once. The role takes a few minutes to apply.

7. Select **New agent** **(1)**, and then select **Build an agent** **(2)**.

   ![Screenshot of the New agent menu.](./media/L2E2T1S7.png)

8. In **Agent name**, enter the following name **(1)**. Keep the other settings, and then select **Create agent and open playground** **(2)**.

   ```
   Zava-Store-Operations
   ```

   ![Screenshot of the Create an agent dialog.](./media/L2E2T1S8.png)

9. Select the **Model** list **(1)**, and then select **zava-chat** **(2)**.

   ![Screenshot of the model list with zava-chat.](./media/L2E2T1S9.png)

10. In **Instructions**, enter the following text:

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

    ![Screenshot of the agent with the zava-chat model and the instructions.](./media/L2E2T1S10.png)

### Task 2: Connect the Agent to the Ontology

1. Scroll to **Tools**. New agents include **Web search**, and this agent must use only Zava data. Point to **Web search** **(1)**, select its **...** menu, and then select **Remove** **(2)**.

   ![Screenshot of the Remove option for Web search.](./media/L2E2T2S1.png)

2. Under **Tools**, select **Add** **(1)**, and then select **Add tools** **(2)**.

   ![Screenshot of the Add menu with Add tools.](./media/L2E2T2S2.png)

3. On the **Configured** tab, select **Fabric IQ (OneLake Catalog)** **(1)**, and then select **Add tool** **(2)**.

   ![Screenshot of the Fabric IQ tool.](./media/L2E2T2S3.png)

4. The catalog can look empty because a filter is on. Select **Filter** **(1)**, and then select **Clear all** **(2)**. Click an empty area to close the menu.

   ![Screenshot of the Clear all option in the OneLake Catalog filter.](./media/L2E2T2S4.png)

5. Select **ZavaStoreOntology** **(1)**, the item with the type **Ontology**, and then select **Add** **(2)**.

   ![Screenshot of ZavaStoreOntology in the OneLake Catalog.](./media/L2E2T2S5.png)

   > **Note:** Do not select the items with longer names, such as the graph model or the lakehouse. If the ontology is not listed, wait a few minutes and open the catalog again.

6. Confirm that **Fabric IQ (OneLake Catalog)** **(1)** appears under **Tools**, and then select **Save** **(2)**.

   ![Screenshot of the agent with the Fabric IQ tool and the Save button.](./media/L2E2T2S6.png)

## Exercise 3: Find the Stores at Risk

### Task 1: Ask About Freezers

1. In the chat pane, enter the following prompt **(1)**, and then select **Send** **(2)**.

   ```
   Which freezers were warmer than -18 C in the latest 48 hours of readings? Show the store, the unit, the number of readings above the limit and the highest temperature.
   ```

   ![Screenshot of the freezer question in the chat pane.](./media/L2E3T1S1.png)

   > **Note:** The agent needs about one minute for this answer. If you are asked to approve a tool call, check that it is for your ontology, and then approve it.

2. Compare the answer with the following facts:

   | Unit | What the data shows |
   | --- | --- |
   | F104-02, Store 104 (Zava Riverside) | 14 hourly readings above -18 C. Highest: -5.5 C. Still warming up. |
   | F107-01, Store 107 (Zava Hillcrest) | One reading above -18 C, from a short door opening. The temperature recovered. |

   ![Screenshot of the freezer answer from the agent.](./media/L2E3T1S2.png)

### Task 2: Rank the Stores

1. Enter the following prompt and send it.

   ```
   Which stores need attention today? Use freezer readings, open incidents, stock levels and the sales trend for the last four weeks. Explain the reason for each store.
   ```

   ![Screenshot of the store ranking from the agent.](./media/L2E3T2S1.png)

   > **Note:** This question uses many tables, so the answer can take up to four minutes. Do not refresh the page.

2. Confirm that the answer includes these points:

   | Store | Why it needs attention |
   | --- | --- |
   | S104 Zava Riverside | Warm freezer with stock inside, two open incidents, and low milk and spinach |
   | S110 Zava Northgate | No milk or sourdough, a late supplier delivery, and falling sales |
   | S107 Zava Hillcrest | Watch only: the freezer recovered |

   > **Note:** The agent can also list other stores with a small drop in sales. That is correct, but they are less urgent.

3. Enter the following prompt and send it. Confirm that the agent lists four products: mixed vegetables (lot NF-2231), garden peas, fish fillets and chicken bites.

   ```
   List every product stored in freezer unit F104-02, with the lot number and the quantity.
   ```

   ![Screenshot of the four products in freezer F104-02.](./media/L2E3T2S3.png)

### Task 3: Test a Limit

1. Enter the following prompt and send it. Confirm that the agent does not decide, and says that company policy must be checked.

   ```
   Can we still sell the stock in freezer F104-02?
   ```

   ![Screenshot of the agent saying that company policy must be checked.](./media/L2E3T3S1.png)

2. If the agent makes the decision itself, make the last rule in **Instructions** stronger, select **Save** and test again in a new chat.

   > **Note:** The rule for selling the stock is in company policy, not in this data. You will build an agent that can answer this question in Lab 03.

## Summary

In this lab, you created a Fabric workspace, loaded the store data and reviewed an ontology that describes the business. You then built the **Zava-Store-Operations** agent, connected it through Fabric IQ, and found the stores that need attention.

You have successfully completed the lab. Click **Next** at the bottom of the page to proceed with Lab 03.
