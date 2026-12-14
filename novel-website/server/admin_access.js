'use strict';

function initAdminAccess(db) {
    db.exec(`
        CREATE TABLE IF NOT EXISTS admin_users (
            user_id INTEGER PRIMARY KEY
                REFERENCES users(id) ON DELETE CASCADE,
            created_at TEXT NOT NULL
                DEFAULT CURRENT_TIMESTAMP
        )
    `);

    const query = db.prepare(`
        SELECT user_id FROM admin_users
        WHERE user_id = ?
    `);

    return userId => !!query.get(userId);
}

module.exports = initAdminAccess;

if (require.main === module) {
    const db = require('./db');
    const isAdmin = initAdminAccess(db);

    const action = process.argv[2] || 'list';

    if (action === 'list') {
        const users = db.prepare(`
            SELECT u.id, u.username,
                CASE WHEN a.user_id IS NULL
                    THEN 'user'
                    ELSE 'admin'
                END AS role
            FROM users u
            LEFT JOIN admin_users a
                ON u.id = a.user_id
            ORDER BY u.id
        `).all();

        console.table(users);

    } else if (
        action === 'grant' || action === 'revoke'
    ) {
        const id = Number(process.argv[3]);

        if (!Number.isSafeInteger(id) || id <= 0) {
            throw new Error('Invalid user ID');
        }

        const user = db.prepare(`
            SELECT id, username
            FROM users WHERE id = ?
        `).get(id);

        if (!user) {
            throw new Error('User not found');
        }

        if (action === 'grant') {
            db.prepare(`
                INSERT OR IGNORE INTO admin_users
                (user_id) VALUES (?)
            `).run(id);
        } else {
            db.prepare(`
                DELETE FROM admin_users
                WHERE user_id = ?
            `).run(id);
        }

        console.log({
            id: user.id,
            username: user.username,
            isAdmin: isAdmin(id)
        });

    } else {
        throw new Error(
            'Usage: list | grant USER_ID | revoke USER_ID'
        );
    }

    db.close();
}
