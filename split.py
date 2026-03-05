import pandas as pd

df = pd.read_csv('superstore.csv', encoding='ISO-8859-1')

initial_df = df.iloc[:8000].copy()
secondary_df = df.iloc[8000:].copy()

duplicate_row = initial_df.iloc[[0]] 
secondary_df = pd.concat([secondary_df, duplicate_row])

scd1_row = initial_df.iloc[[1]].copy()
scd1_row['Customer Name'] = 'Updated Name Test'
secondary_df = pd.concat([secondary_df, scd1_row])

scd2_row = initial_df.iloc[[2]].copy()
scd2_row['Region'] = 'Mars Colony'
secondary_df = pd.concat([secondary_df, scd2_row])

initial_df.to_csv('Initial_Load.csv', index=False)
secondary_df.to_csv('Secondary_Load.csv', index=False)

print("Done!")