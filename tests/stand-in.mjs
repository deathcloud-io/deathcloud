// Stands in for deathcloud.io. It keeps what the script sends, and answers as a test tells it to.
import { randomBytes } from "node:crypto";
import { createServer } from "node:http";

export const secret = randomBytes(32).toString("base64url");
export const key = randomBytes(32).toString("base64url");

const page = "/approve?request=0b5f1c2e-1111-4222-8333-444455556666";

/** An answer of the server: values first, then the lines to print. */
export const answer = (values, says = [], status = 200) => ({
  status,
  body: [
    ...Object.entries(values).map(([name, value]) => `${name}=${value}`),
    ...says.map((line) => `say=${line}`),
    "",
  ].join("\n"),
});

export const answers = {
  waiting: answer({ status: "waiting" }, [
    "Still waiting. The request lasts until 6:05 PM.",
  ]),
  approved: answer({ status: "approved", key }),
  denied: answer({ status: "denied" }, ["Denied. Nothing was uploaded."]),
  expired: answer({ status: "expired" }, [
    "The request expired. Run the command again.",
  ]),
  live: answer({ status: "live", link: "https://deathcloud.app/c/x" }, [
    "Your DeathCloud is live: https://deathcloud.app/c/x",
    "It dies Sat, Dec 26 at 6:05 PM.",
    "1 of 30 clouds used this month.",
  ]),
  signedOut: answer({ status: "signed-out" }, [
    "Signed out. This machine can no longer upload.",
  ]),
};

/**
 * Starts the server. Every route has one answer, a list of answers of which the last one stays,
 * or a function that gets the request and the response.
 */
export async function startStandIn(routes = {}) {
  const asked = [];
  const server = createServer(async (request, response) => {
    const { pathname, search } = new URL(request.url, "http://localhost");
    const route = pathname.replace("/api/agent/", "");
    const planned = {
      requests: () =>
        answer({ status: "waiting", secret, address: standIn.url + page }, [
          `Open this page to approve: ${standIn.url}${page}`,
          "Check that the page shows this code: BCD-FGH",
          "Waiting for you to approve in the browser.",
        ]),
      claim: answers.approved,
      clouds: answers.live,
      "sign-out": answers.signedOut,
      ...standIn.routes,
    }[route];
    let next = planned;
    if (Array.isArray(planned)) {
      next = planned.length > 1 ? planned.shift() : planned[0];
    }
    const { headers, socket } = request;
    const entry = { route, search, headers, socket };
    asked.push(entry);
    if (typeof next === "function") next = await next(request, response);
    if (!next) return;
    const chunks = [];
    for await (const chunk of request) chunks.push(chunk);
    if (route === "clouds") {
      const form = await new Response(Buffer.concat(chunks), {
        headers: { "Content-Type": request.headers["content-type"] },
      }).formData();
      const { archive, ...fields } = Object.fromEntries(form);
      entry.fields = fields;
      entry.archive = Buffer.from(await archive.arrayBuffer());
    }
    response.writeHead(next.status, { "Content-Type": "text/plain" });
    response.end(next.body);
  });
  await new Promise((ready) => server.listen(0, "127.0.0.1", ready));
  const standIn = {
    url: `http://127.0.0.1:${server.address().port}`,
    page,
    routes,
    asked,
    /** The requests to one route. */
    to: (route) => asked.filter((entry) => entry.route === route),
    close: () => {
      server.closeAllConnections();
      server.close();
    },
  };
  return standIn;
}
