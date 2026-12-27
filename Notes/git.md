# git

# Count lines of code
git ls-files | xargs wc -l

refactor(Question): updated code for new database model fields and optimized components for Question

- Adjusted code to align with updated database model fields for improved compatibility
- Optimized logic and performance of Question components for better efficiency
- Separated McqQuestion Components for clear separation of concerns

### Standard Git Commit Message Format

1. **Title (short summary of the changes)**

    ```
    type(scope): brief description
    ```

    - **type**: Specifies the type of change. Some standard types are:
      - **feat**: A new feature
      - **fix**: A bug fix
      - **docs**: Documentation only changes
      - **style**: Code style changes (formatting, missing semicolons, etc.)
      - **refactor**: Code changes that neither fix a bug nor add a feature
      - **perf**: Performance improvements
      - **test**: Adding or updating tests
      - **chore**: Maintenance changes, such as updating dependencies
    - **scope** (optional): A short identifier for what part of the codebase is affected (e.g., `api`, `ui`, `database`).
    - **description**: Briefly summarizes the change (50 characters or less).

    **Example:**
    ```
    feat(api): add new endpoint for user login
    ```

2. **Body (detailed description)**

    - The body explains **what** the commit does and **why**. This can be multiple lines and should provide necessary context.
    - Use bullet points or paragraphs, but keep each line under 72 characters for readability.

    **Example:**
    ```
    This commit adds a new endpoint to handle user login functionality.
    It validates user credentials and returns a JWT token if successful.

    - Added validation for email and password
    - Updated error handling for missing parameters
    ```

3. **Footer (optional)**

    - Use the footer to reference issues or pull requests, or note breaking changes.
    - Use keywords like `Closes #issue_number` to automatically close an issue when the commit is merged.
    - For breaking changes, start the line with `BREAKING CHANGE:`.

    **Example:**
    ```
    Closes #42
    ```

### Full Example

```
feat(auth): add login functionality for users

This commit introduces a new login endpoint allowing users to authenticate.
The endpoint validates credentials and returns a JWT token for session management.

- Added JWT generation
- Implemented password encryption
- Updated error handling for invalid login attempts

Closes #123
BREAKING CHANGE: The password hashing algorithm has changed to bcrypt.
```

Using this format makes your commit messages more readable, especially in team settings or larger projects!