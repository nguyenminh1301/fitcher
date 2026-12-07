# Using the API

The web app is a client of the same API you can call yourself. The examples below use the [development setup](../CONTRIBUTING.md#development-setup), which publishes the API on port 8000. The released image publishes only the web app on port 3000.

The API streams each answer as server-sent events. A request from the local machine needs no sign-in; a request that changes something must name the page it comes from in `Origin`, which the example sends:

```bash
curl -N -H "Content-Type: application/json" -H "Origin: http://127.0.0.1:8000" -d '{"question":"Top 10 best-selling products in Q1 2024 compared with Q1 2025","timezone":"Asia/Ho_Chi_Minh"}' http://127.0.0.1:8000/ask
```

The stream reports each step as it starts and finishes, then sends the SQL, the result, the chart and the summary. A question that cannot be answered ends with a clarifying question, a refusal, a blocked notice or an error instead.

## Conversations

The response names the conversation it started. Send that id with the next question to ask a follow-up, and send a clarifying option's id as `clarify_option` to answer with it. Closing the connection stops the run and its database query.

## Limits

The owner may ask 10 questions a minute by default, and the instance answers 4 at once (1 to 64, set on the Security page or with `PUT /settings/limits`); more wait their turn.

## Other endpoints

The same API manages conversations, sources, models and the console's pages. The interactive [API docs](http://localhost:8000/docs) of a running development stack list every endpoint.
