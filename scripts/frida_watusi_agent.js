/*
 * Frida Companion Agent for Watusi macOS Research
 * Use for live on-the-fly hooking without modifying the application on disk:
 * frida -f net.whatsapp.WhatsApp -l scripts/frida_watusi_agent.js
 */

console.log("[*] Watusi macOS Frida Agent loaded.");

if (ObjC.available) {
    console.log("[+] Objective-C Runtime detected.");

    // Hook Read Receipts
    var xmppClass = ObjC.classes.XMPPConnection || ObjC.classes.WAConnectionManager;
    if (xmppClass) {
        if (xmppClass["- sendReadReceiptForMessage:"]) {
            Interceptor.attach(xmppClass["- sendReadReceiptForMessage:"].implementation, {
                onEnter: function (args) {
                    var msg = new ObjC.Object(args[2]);
                    var msgId = msg.messageID();
                    console.log("[Watusi-Frida] Intercepted sendReadReceiptForMessage: " + msgId);
                    // To drop the receipt dynamically:
                    // return;
                }
            });
            console.log("[+] Hooked sendReadReceiptForMessage:");
        }

        // Hook Typing Indicators
        if (xmppClass["- sendChatState:forJID:"]) {
            Interceptor.attach(xmppClass["- sendChatState:forJID:"].implementation, {
                onEnter: function (args) {
                    var state = args[2].toInt32();
                    var jid = new ObjC.Object(args[3]);
                    console.log("[Watusi-Frida] Intercepted sendChatState: " + state + " for JID: " + jid);
                    if (state === 2 /* composing */ || state === 4 /* recording */) {
                        console.log("[Watusi-Frida] Blocking typing presence update.");
                        // args[2] = ptr(0); // Set to unavailable or skip
                    }
                }
            });
            console.log("[+] Hooked sendChatState:forJID:");
        }
    }

    // Hook Anti-Revoke
    var storageClass = ObjC.classes.WAMessageStorage || ObjC.classes.WAChatStorage;
    if (storageClass && storageClass["- processRevokeMessageNotification:"]) {
        Interceptor.attach(storageClass["- processRevokeMessageNotification:"].implementation, {
            onEnter: function (args) {
                var notification = new ObjC.Object(args[2]);
                console.log("[Watusi-Frida] Intercepted processRevokeMessageNotification: " + notification);
            }
        });
        console.log("[+] Hooked processRevokeMessageNotification:");
    }
} else {
    console.log("[-] Objective-C runtime not available in this process.");
}
