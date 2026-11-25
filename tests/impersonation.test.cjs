const fs = require("node:fs");
const { initializeTestEnvironment, assertFails } = require("@firebase/rules-unit-testing");
const { doc, setDoc } = require("firebase/firestore");

(async () => {
  const env = await initializeTestEnvironment({
    projectId: "smart-nursery-c0758",
    firestore: {
      host: "127.0.0.1",
      port: 8080,
      rules: fs.readFileSync("firestore.rules", "utf8")
    }
  });

  try {
    await env.clearFirestore();

    await env.withSecurityRulesDisabled(async ctx => {
      await setDoc(doc(ctx.firestore(), "users", "admin1"), {
        role: "admin",
        status: "active"
      });
    });

    const db = env.authenticatedContext("admin1").firestore();

    await assertFails(setDoc(doc(db, "admin_messages", "fake1"), {
      parentId: "family1",
      senderUid: "parent1",
      senderRole: "parent",
      message: "Fake parent message",
      createdAt: new Date(),
      readByAdmin: false
    }));

    console.log("PASS: Admin impersonation blocked");
  } catch (error) {
    console.log("FAIL: Admin impersonation was not blocked");
    process.exitCode = 1;
  } finally {
    await env.cleanup();
  }
})();
