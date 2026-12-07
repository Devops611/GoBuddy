//! Pure RBAC decision foundation. Resource membership and tenant checks must
//! succeed before this module is called; it does not authenticate a caller.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Role {
    Owner,
    Admin,
    Manager,
    Operator,
    Viewer,
}

impl TryFrom<&str> for Role {
    type Error = ();
    fn try_from(value: &str) -> Result<Self, Self::Error> {
        match value {
            "owner" => Ok(Self::Owner),
            "admin" => Ok(Self::Admin),
            "manager" => Ok(Self::Manager),
            "operator" => Ok(Self::Operator),
            "viewer" => Ok(Self::Viewer),
            _ => Err(()),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
// The full capability table is declared ahead of the endpoints that consume it;
// `permits` is the single policy source and must stay exhaustive.
#[allow(dead_code)]
pub enum Action {
    ViewProject,
    CreateProject,
    ManageAgents,
    ManageOrganization,
    ConfigureProviders,
    AssignTask,
    StartWorkflow,
    StopWorkflow,
    ApproveDeployment,
    ManageSecrets,
    ViewAudit,
}

/// `resource_authorized` must originate from a trusted database membership
/// check, never a client claim. High-risk actions still require action-bound
/// approvals, MFA and policy checks outside this function.
pub fn permits(role: Role, action: Action, resource_authorized: bool) -> bool {
    if !resource_authorized {
        return false;
    }
    use Action::*;
    use Role::*;
    match action {
        ViewProject => true,
        CreateProject | AssignTask | StartWorkflow | StopWorkflow => {
            matches!(role, Owner | Admin | Manager | Operator)
        }
        ManageAgents | ViewAudit => matches!(role, Owner | Admin | Manager),
        ManageOrganization | ConfigureProviders => matches!(role, Owner | Admin),
        ApproveDeployment | ManageSecrets => matches!(role, Owner),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn unknown_role_fails_closed() {
        assert!(Role::try_from("superadmin").is_err());
    }
    #[test]
    fn viewer_cannot_execute() {
        assert!(!permits(Role::Viewer, Action::StartWorkflow, true));
    }
    #[test]
    fn manager_cannot_deploy() {
        assert!(!permits(Role::Manager, Action::ApproveDeployment, true));
    }
    #[test]
    fn admin_needs_explicit_delegation_for_deployment() {
        assert!(!permits(Role::Admin, Action::ApproveDeployment, true));
    }
    #[test]
    fn owner_cannot_cross_scope() {
        assert!(!permits(Role::Owner, Action::ViewProject, false));
    }
    #[test]
    fn manager_can_manage_scoped_agents() {
        assert!(permits(Role::Manager, Action::ManageAgents, true));
    }
}
