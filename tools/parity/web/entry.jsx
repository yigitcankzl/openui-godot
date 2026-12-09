import React from "react";
import { createRoot } from "react-dom/client";
import { Renderer } from "@openuidev/react-lang";
import { ThemeProvider, library } from "@openuidev/intelligent-ui-library";

const root = document.getElementById("root");
const report = (errors) => {
  if (errors?.length) console.error("[react errors]", JSON.stringify(errors));
};
const reportParse = (result) => {
  if (result?.meta?.errors?.length) console.error("[react parse]", JSON.stringify(result.meta));
};

createRoot(root).render(
  React.createElement(
    ThemeProvider,
    { mode: "light" },
    React.createElement(Renderer, {
      response: window.__PARITY_PROGRAM__,
      library,
      onError: report,
      onParseResult: reportParse,
    }),
  ),
);
