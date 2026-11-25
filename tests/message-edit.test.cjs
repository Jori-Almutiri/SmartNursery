const fs = require("node:fs");
const { initializeTestEnvironment, assertFails } = require("@firebase/rules-unit-testing");
const { doc, setDoc, updateDoc } = require("firebase/firestore");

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
      const db = ctx.firestore();
      await setDoc(doc(db, "users", "parent1"), {
        role: "parent", status: "active", parentId: "family1"
      });
      await setDoc(doc(db, "users", "admin1"), {
        role: "admin", status: "active"
      });
      await setDoc(doc(db, "admin_messages", "msg1"), {
        parentId: "family1",
        senderUid: "parent1",
        senderRole: "parent",
        message: "Original message",
        readByAdmin: false
      });
    });

    const parent = env.authenticatedContext("parent1").firestore();
    const admin = env.authenticatedContext("admin1").firestore();

    await assertFails(updateDoc(doc(parent, "admin_messages", "msg1"), {
      message: "Changed message"
    }));
    console.log("PASS: Parent cannot edit message");

    await assertFails(updateDoc(doc(admin, "admin_messages", "msg1"), {
      message: "Changed by admin"
    }));
    console.log("PASS: Admin cannot edit message");

    console.log("RESULT: 2/2 passed");
  } catch (error) {
    console.log("FAIL:", error.message);
    process.exitCode = 1;
  } finally {
    await env.cleanup();
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
