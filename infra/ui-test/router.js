import cf from "cloudfront";

const kvs = cf.kvs();

function respond(statusCode, contentType, body) {
  return {
    statusCode: statusCode,
    headers: {
      "content-type": { value: contentType },
      "cache-control": { value: "no-store" },
    },
    body: { encoding: "text", data: body },
  };
}

async function handler(event) {
  const request = event.request;

  if (request.uri.startsWith("/api/")) {
    const message = "The API is not deployed in this environment.";
    const body = JSON.stringify({ code: "not_found", message: message });
    return respond(404, "application/json", body);
  }

  if (request.uri.startsWith("/releases/")) {
    return request;
  }

  try {
    const version = await kvs.get("active");
    request.uri = "/releases/" + version + "/index.html";
    return request;
  } catch (err) {
    console.log("Cannot read the active version: " + err);
    return respond(503, "text/plain", "No UI version is active yet.");
  }
}
