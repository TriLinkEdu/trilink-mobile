# Student Chat - API Endpoints Usage

## Currently Used by Mobile

### Conversations
- `GET /conversations` - List user conversations
- `POST /conversations` - Create new conversation
- `GET /conversations/:id/messages` - Fetch messages
- `POST /conversations/:id/messages` - Send message

### Media
- `POST /chat/upload` - Upload images/files

### Users & Connections
- `GET /users/search` - Search users
- `POST /connections/request` - Send connection request
- `PUT /connections/:id/accept` - Accept connection
- `PUT /connections/:id/reject` - Reject connection
- `GET /connections` - List connections

### Blocking
- `POST /blocked-users` - Block user
- `DELETE /blocked-users/:id` - Unblock user
- `GET /blocked-users` - List blocked users

### Profile
- `GET /users/:id/interaction-profile` - Get user profile
- `GET /conversations/:id/members` - Get conversation members

## Backend-Ready (Not Yet Connected)
- `PATCH /conversations/:id/messages/:msgId` - Edit message
- `DELETE /conversations/:id/messages/:msgId` - Delete message
- `POST /conversations/:id/messages/:msgId/reactions` - Add reaction
- `POST /conversations/:id/messages/:msgId/read` - Mark as read
- `GET /messages/:id/read-receipts` - Get read receipts
- `GET /conversations/:id/media` - Media gallery
- `GET /users/presence` - Online status
- `DELETE /conversations/:id/members/:userId` - Remove member

## Total
- **Used:** 15 endpoints
- **Available but unused:** 8 endpoints
- **Utilization:** 65%
