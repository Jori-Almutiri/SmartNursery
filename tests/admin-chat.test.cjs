const fs = require("node:fs");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, setDoc, updateDoc, deleteDoc } = require("firebase/firestore");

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
      await setDoc(doc(db, "users", "admin1"), {
        role: "admin", status: "active"
      });
      await setDoc(doc(db, "users", "parent1"), {
        role: "parent", status: "active", parentId: "family1"
      });
      await setDoc(doc(db, "admin_messages", "msg1"), {
        parentId: "family1",
        senderUid: "parent1",
        senderRole: "parent",
        message: "Hello",
        readByAdmin: false
      });
      await setDoc(doc(db, "admin_messages", "msg2"), {
        parentId: "family1",
        senderUid: "admin1",
        senderRole: "admin",
        message: "Welcome",
        readByParent: false
      });
    });

    const admin = env.authenticatedContext("admin1").firestore();
    const parent = env.authenticatedContext("parent1").firestore();

    const tests = [
      ["Admin sends reply", () => assertSucceeds(setDoc(doc(admin, "admin_messages", "reply1"), {
        parentId: "family1", senderUid: "admin1",
        senderRole: "admin", message: "Hi",
        createdAt: new Date(), readByAdmin: true,
        readByParent: false
      }))],
      ["Admin marks parent message read", () => assertSucceeds(updateDoc(doc(admin, "admin_messages", "msg1"), {
        readByAdmin: true, readByAdminAt: new Date()
      }))],
      ["Parent marks admin message read", () => assertSucceeds(updateDoc(doc(parent, "admin_messages", "msg2"), {
        readByParent: true, readByParentAt: new Date()
      }))],
      ["Parent cannot delete message", () => assertFails(deleteDoc(doc(parent, "admin_messages", "msg1")))],
      ["Admin cannot delete message", () => assertFails(deleteDoc(doc(admin, "admin_messages", "msg1")))]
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
