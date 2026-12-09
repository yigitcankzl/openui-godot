import { generateSystemPrompt } from "@openuidev/lang-core";
import fs from "node:fs";

const library = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const prompt = generateSystemPrompt({
  library,
  promptOptions: {
    editMode: true,
    toolCalls: true,
    bindings: true,
    builtinFunctions: true,
  },
});

fs.writeFileSync(process.argv[3], prompt);
