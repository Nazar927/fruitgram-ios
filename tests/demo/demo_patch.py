"""Test builds only: starts the made-up account from FruitgramDemo.swift.
apply_fruitgram.py uses this when FRUITGRAM_DEMO=1, official builds never do."""


def apply(edit):
    ui = "submodules/TelegramUI/Sources/"
    edit(ui + "AppDelegate.swift",
         ("        let sharedContextSignal = currentPresentationDataAndSettings(accountManager: accountManager, systemUserInterfaceStyle: systemUserInterfaceStyle)\n",
          """        let sharedContextSignal = FruitgramDemo.prepare(accountManager: accountManager)
        |> mapToSignal { _ -> Signal<InitialPresentationDataAndSettings, NoError> in
            return currentPresentationDataAndSettings(accountManager: accountManager, systemUserInterfaceStyle: systemUserInterfaceStyle)
        }
""", 1))
    edit(ui + "ApplicationContext.swift",
         ("        let _ = Fruitgram.refreshBlocked(account: context.account).startStandalone()\n",
          "        let _ = Fruitgram.refreshBlocked(account: context.account).startStandalone()\n"
          "        FruitgramDemo.start(context: context, accountManager: accountManager, rootController: self.rootController)\n", 1),
         # No pages about notifications and contacts in front of the pictures.
         ("            let permissionsPosition = ValuePromise(0, ignoreRepeated: true)\n",
          "            let permissionsPosition = ValuePromise(FruitgramDemo.isOn ? 100 : 0, ignoreRepeated: true)\n", 1))
