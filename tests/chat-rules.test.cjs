const fs = require("node:fs");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, getDoc, setDoc, updateDoc } = require("firebase/firestore");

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

    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();

      await setDoc(doc(db, "users", "parent1"), {
        role: "parent", status: "active", parentId: "family1"
      });
      await setDoc(doc(db, "users", "parent2"), {
        role: "parent", status: "active", parentId: "family2"
      });
      await setDoc(doc(db, "users", "admin1"), {
        role: "admin", status: "active"
      });
      await setDoc(doc(db, "admin_messages", "msg1"), {
        parentId: "family1", senderUid: "parent1",
        senderRole: "parent", message: "Hello",
        readByAdmin: false
      });
    });

    const parent1 = env.authenticatedContext("parent1").firestore();
    const parent2 = env.authenticatedContext("parent2").firestore();
    const admin = env.authenticatedContext("admin1").firestore();
    const guest = env.unauthenticatedContext().firestore();
    const message = doc(parent1, "admin_messages", "msg1");

    const tests = [
      ["Parent reads own chat", () => assertSucceeds(getDoc(message))],
      ["Other parent blocked", () => assertFails(getDoc(doc(parent2, "admin_messages", "msg1")))],
      ["Admin reads chat", () => assertSucceeds(getDoc(doc(admin, "admin_messages", "msg1")))],
      ["Guest blocked", () => assertFails(getDoc(doc(guest, "admin_messages", "msg1")))],
      ["Parent sends own message", () => assertSucceeds(setDoc(doc(parent1, "admin_messages", "new1"), {
        parentId: "family1", senderUid: "parent1", senderRole: "parent",
        message: "Hi", createdAt: new Date(), readByAdmin: false
      }))],
      ["Parent cannot send for another family", () => assertFails(setDoc(doc(parent1, "admin_messages", "new2"), {
        parentId: "family2", senderUid: "parent1", senderRole: "parent",
        message: "Hi", createdAt: new Date(), readByAdmin: false
      }))],
      ["Parent cannot mark own message as admin-read", () => assertFails(updateDoc(message, {
        readByAdmin: true
      }))]
    ];

    let passed = 0;
    for (const [name, run] of tests) {
      try {
        await run();
        console.log("PASS:", name);
        passed++;
      } catch (error) {
        console.log("FAIL:", name, error.message);
      }
    }

    console.log(`RESULT: ${passed}/${tests.length} passed`);
    if (passed !== tests.length) process.exitCode = 1;
  } finally {
    await env.cleanup();
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
