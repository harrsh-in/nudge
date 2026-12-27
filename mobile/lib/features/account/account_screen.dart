import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/app_icons.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/widgets/delete_row.dart';
import 'package:nudge/core/widgets/field_row.dart';
import 'package:nudge/core/widgets/page_row.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/change_name_dialog.dart';

// The account as one list: each row opens its own dialog or page (user choice).
class AccountScreen extends StatelessWidget {
  const AccountScreen(this.account, {super.key});

  final Account account;

  @override
  Widget build(BuildContext context) => AccountPage(
    title: 'Account',
    // Apart from the rest, as nothing brings an account back.
    footer: DeleteRow(
      label: 'Delete account',
      inset: 0,
      onTap: () => context.pushNamed(AppRoute.deleteAccount.name),
    ),
    children: [
      FieldRow(
        label: 'Name',
        icon: nameIcon,
        inset: 0,
        value: account.name,
        onTap: () => showChangeNameDialog(context, account),
      ),
      FieldRow(
        label: 'Email',
        icon: emailIcon,
        inset: 0,
        value: account.email,
        onTap: () => context.pushNamed(AppRoute.changeEmail.name),
      ),
      const PageRow(
        label: 'Password',
        icon: Icons.password,
        route: AppRoute.changePassword,
      ),
    ],
  );
}
