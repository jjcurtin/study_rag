#### Activity Generation ####
#Date: 11/16/2026
#Author: Jacki Zhang

options(conflicts.policy = "depends.ok")
library(tidyverse)
library(ragnar)
library(ellmer)
library(stringr)

#recall store
store <- ragnar_store_connect(
  "manual.duckdb",
  read_only = FALSE
)

ragnar_store_inspect(store)

system_prompt <- readLines("system_prompt_update.md", warn = FALSE) |>
  paste(collapse = "\n") |>
  str_remove_all("\\*\\*|(?m)^#{1,6}\\s+")

cat(system_prompt)

#one script that build the rag 

creds <- readr::read_csv(
  "S:/other/credentials_jackie.csv",
  show_col_types = FALSE
)

chat <- ellmer::chat_azure_openai(
  endpoint = creds$url,
  model = "gpt-5.6-luna",
  system_prompt = system_prompt,
  credentials = function() creds$key,
  api_args = list(
    reasoning_effort = "none"
  )
)

#testing retrival

ragnar_register_tool_retrieve(
  chat,
  store,
  top_k = 15
)

chat$set_turns(list())

prompt <- "Create a therapeutic activity for an individual seeking to better manage cravings to drink alcohol."

prompt <- "Create a therapeutic activity for an individual seeking to strengthen their motivation to change their alcohol use."

prompt <- "Create a therapeutic activity for an individual seeking to better manage intense emotions without relying on alcohol."

response <- chat$chat(prompt)

dir.create("output", showWarnings = FALSE)
file <- file.path("output", paste0("activity_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".txt"))

paste0(
  "User Prompt:\n", prompt,
  "\n\n",
  "Output:\n", as.character(response)
) |>
  writeLines(file)





