<?php

namespace App\Http\Controllers;

use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Validator;

class AuthController extends Controller
{
    public function login(Request $request)
    {
        // 1. Validamos que el usuario envíe correo y clave
        $validator = Validator::make($request->all(), [
            'email' => 'required|email',
            'password' => 'required',
        ]);

        if ($validator->fails()) {
            return response()->json(['errors' => $validator->errors()], 422);
        }

        // 2. Buscamos al usuario por su email
        $user = User::where('email', $request->email)->first();

        if (!$user) {
            return response()->json([
                'status' => 'error',
                'message' => 'El correo electrónico no está registrado en nuestro sistema.'
            ], 404);
        }

        // 3. Contraseña correcta
        if (!Hash::check($request->password, $user->password)) {
            return response()->json([
                'status' => 'error',
                'message' => 'Credenciales incorrectas. Revisa tu email o contraseña.'
            ], 401);
        }

        // 4. Usuario habilitado
        if (!$user->activo) {
            return response()->json([
                'status' => 'error',
                'message' => 'Tu usuario está desactivado. Contacta al administrador.'
            ], 403);
        }

        // 5. Token de Sanctum para el frontend
        $token = $user->createToken('token-cajaac')->plainTextToken;

        return response()->json([
            'status' => 'success',
            'message' => '¡Bienvenido al sistema!',
            'data' => [
                'token' => $token,
                'user' => [
                    'id' => $user->id,
                    'nombre' => $user->name,
                    'email' => $user->email,
                    'rol' => $user->rol,
                    'cargo' => $user->cargo,
                ]
            ]
        ], 200);
    }

    public function logout(Request $request)
    {
        // Borramos el token actual para cerrar la sesión
        $request->user()->currentAccessToken()->delete();

        return response()->json([
            'message' => 'Sesión cerrada correctamente'
        ]);
    }
}
